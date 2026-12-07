import Foundation
import CoreFoundation
import Darwin

let sessionDuration: TimeInterval = 8 * 60 * 60

struct AwakeError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

protocol SaverPreferences {
    var isManaged: Bool { get }
    func read() -> Int?
    func write(_ value: Int?) throws
}

final class SystemSaverPreferences: SaverPreferences {
    private let domain = "com.apple.screensaver" as CFString
    private let key = "idleTime" as CFString
    var isManaged: Bool { CFPreferencesAppValueIsForced(key, domain) }

    func read() -> Int? {
        CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
        return (CFPreferencesCopyValue(key, domain, kCFPreferencesCurrentUser,
                                      kCFPreferencesCurrentHost) as? NSNumber)?.intValue
    }

    func write(_ value: Int?) throws {
        CFPreferencesSetValue(key, value.map { NSNumber(value: $0) }, domain,
                              kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
        guard CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser,
                                       kCFPreferencesCurrentHost), read() == value else {
            throw AwakeError(message: "自动屏保设置未保存。请检查系统设置或设备管理策略。")
        }
    }
}

struct SessionJournal: Codable {
    let id: UUID
    let originalIdleTime: Int?
    let changedIdleTime: Bool
    let expiresAt: Date
}

struct GuardMessage: Codable {
    let state: String
    let detail: String
    let expiresAt: Date?
    let caffeinatePID: Int32?
    let screenSaverPaused: Bool?
}

func defaultStateDirectory() -> URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("AwakeEight", isDirectory: true)
}

// The lock belongs to the guard process. A second process must not overwrite its backup.
final class SessionLock {
    private let fd: Int32
    init(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        fd = open(directory.appendingPathComponent("session.lock").path,
                  O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw AwakeError(message: "无法创建会话锁文件。") }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            close(fd)
            throw AwakeError(message: "已有保活会话正在运行。请先关闭原会话。")
        }
    }
    deinit { flock(fd, LOCK_UN); close(fd) }
}

final class GuardSession {
    let directory: URL
    let preferences: SaverPreferences
    private let lock: SessionLock
    private(set) var caffeinate: Process?
    private(set) var screenSaverPaused = false
    private var journalURL: URL { directory.appendingPathComponent("session.plist") }

    init(directory: URL, preferences: SaverPreferences) throws {
        self.directory = directory
        self.preferences = preferences
        self.lock = try SessionLock(directory: directory)
    }

    func recover() throws {
        guard FileManager.default.fileExists(atPath: journalURL.path) else { return }
        let journal = try PropertyListDecoder().decode(SessionJournal.self,
                                                       from: Data(contentsOf: journalURL))
        // Preserve a setting the user changed during the session.
        if journal.changedIdleTime && preferences.read() == 0 {
            guard !preferences.isManaged else {
                throw AwakeError(message: "屏保设置现由组织管理，已保留恢复记录。请联系管理员检查。")
            }
            try preferences.write(journal.originalIdleTime)
        }
        try FileManager.default.removeItem(at: journalURL)
    }

    func start(until deadline: Date) throws -> Int32 {
        try recover()
        guard deadline > Date() else { throw AwakeError(message: "会话已到期。") }
        let original = preferences.read()
        let journal = SessionJournal(id: UUID(), originalIdleTime: original,
                                     changedIdleTime: original != 0 && !preferences.isManaged,
                                     expiresAt: deadline)
        // Save before changing the preference so crash recovery always has the original value.
        try PropertyListEncoder().encode(journal).write(to: journalURL, options: .atomic)
        do {
            if journal.changedIdleTime { try preferences.write(0) }
            screenSaverPaused = preferences.read() == 0
            let child = Process()
            child.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
            child.arguments = ["-di", "-t", String(max(1, Int(ceil(deadline.timeIntervalSinceNow)))),
                               "-w", String(getpid())]
            child.standardInput = FileHandle.nullDevice
            child.standardOutput = FileHandle.nullDevice
            child.standardError = FileHandle.nullDevice
            try child.run()
            caffeinate = child
            return child.processIdentifier
        } catch {
            try recover()
            throw error
        }
    }

    func stop() throws {
        if let child = caffeinate, child.isRunning {
            child.terminate()
            child.waitUntilExit()
        }
        caffeinate = nil
        try recover()
    }
}

func emitGuardMessage(_ state: String, _ detail: String, deadline: Date? = nil, pid: Int32? = nil,
                      saverPaused: Bool? = nil) {
    let message = GuardMessage(state: state, detail: detail, expiresAt: deadline, caffeinatePID: pid,
                               screenSaverPaused: saverPaused)
    if let data = try? JSONEncoder().encode(message) {
        let line = data + Data([10])
        _ = line.withUnsafeBytes { write(STDOUT_FILENO, $0.baseAddress!, $0.count) }
    }
}

// A separate process restores screen saver settings even if the menu bar app crashes.
// EOF on the private control pipe means the owning app has gone away.
func runGuard(directory: URL, preferences: SaverPreferences, duration: TimeInterval,
              recoverOnly: Bool = false, lidMonitor: LidMonitor = LidMonitor()) -> Never {
    signal(SIGPIPE, SIG_IGN)
    let session: GuardSession
    do { session = try GuardSession(directory: directory, preferences: preferences) }
    catch { emitGuardMessage("error", error.localizedDescription); exit(1) }
    if recoverOnly {
        do { try session.recover(); emitGuardMessage("recovered", "已恢复自动屏保设置。") }
        catch { emitGuardMessage("error", error.localizedDescription); exit(1) }
        exit(0)
    }
    if lidMonitor.isClosed {
        emitGuardMessage("stopped", "盖子已合上，保持关闭。")
        exit(0)
    }

    let deadline = Date().addingTimeInterval(duration)
    do {
        let pid = try session.start(until: deadline)
        let detail = session.screenSaverPaused ? "保持唤醒中，自动屏保已暂停。" :
            "保持唤醒中；自动屏保由组织管理，仍可能锁屏。"
        emitGuardMessage("ready", detail, deadline: deadline, pid: pid,
                         saverPaused: session.screenSaverPaused)
    } catch { emitGuardMessage("error", error.localizedDescription); exit(1) }

    var finishing = false
    func finish(_ reason: String) {
        guard !finishing else { return }
        finishing = true
        do { try session.stop(); emitGuardMessage("stopped", reason); exit(0) }
        catch { emitGuardMessage("error", error.localizedDescription); exit(1) }
    }

    lidMonitor.start { finish("合盖已自动关闭，自动屏保设置已恢复。") }

    let input = DispatchSource.makeReadSource(fileDescriptor: STDIN_FILENO, queue: .main)
    input.setEventHandler {
        var bytes = [UInt8](repeating: 0, count: 128)
        let count = read(STDIN_FILENO, &bytes, bytes.count)
        if count >= 0 { finish("已关闭，自动屏保设置已恢复。") }
    }
    input.resume()

    let timer = DispatchSource.makeTimerSource(queue: .main)
    timer.schedule(deadline: .now(), repeating: .seconds(1))
    var tick = 0
    timer.setEventHandler {
        if Date() >= deadline { finish("定时会话已结束，自动屏保设置已恢复。") }
        if session.caffeinate?.isRunning != true { finish("保活进程已结束，自动屏保设置已恢复。") }
        tick += 1
        if tick % 5 == 0 && session.screenSaverPaused && preferences.read() != 0 {
            finish("屏保设置已更改，保活会话已结束。")
        }
    }
    timer.resume()

    var signals: [DispatchSourceSignal] = []
    for number in [SIGTERM, SIGINT, SIGHUP] {
        signal(number, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
        source.setEventHandler { finish("已退出，自动屏保设置已恢复。") }
        source.resume()
        signals.append(source)
    }
    withExtendedLifetime((session, input, timer, signals, lidMonitor)) { dispatchMain() }
}
