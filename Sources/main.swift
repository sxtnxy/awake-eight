import AppKit
import Foundation

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var guardProcess: Process?
    private var controlPipe: Pipe?
    private var eventPipe: Pipe?
    private var eventBuffer = Data()
    private var expiresAt: Date?
    private var selection: SessionSelection = .off
    private var screenSaverPaused = false
    private var busy = false
    private var failure: String?
    private var timer: Timer?
    private var quitting = false
    private var workspaceObservers: [NSObjectProtocol] = []
    private var lockObserver: NSObjectProtocol?
    private var lidMonitor: LidMonitor?
    private var lastStopReason: String?
    private var active: Bool { expiresAt != nil }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let others = NSRunningApplication.runningApplications(withBundleIdentifier:
                        Bundle.main.bundleIdentifier ?? "local.awake-eight.menubar")
            .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
        if !others.isEmpty { exit(0) }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(statusClicked(_:))
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.render() }
        RunLoop.main.add(timer!, forMode: .common)
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(center.addObserver(forName: NSWorkspace.willSleepNotification,
                                                     object: nil, queue: .main) { [weak self] _ in
            self?.lastStopReason = "系统休眠，保活已自动关闭。"
            self?.stopSynchronously()
            self?.render()
        })
        workspaceObservers.append(center.addObserver(forName: NSWorkspace.didWakeNotification,
                                                     object: nil, queue: .main) { [weak self] _ in
            // A suspended app can miss the pre-sleep event; waking must never resume a session.
            self?.stopSynchronously()
            self?.render()
        })
        lockObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.screenIsLocked"), object: nil,
            queue: .main) { [weak self] _ in self?.stop() }
        let monitor = LidMonitor()
        lidMonitor = monitor
        monitor.start { [weak self] in
            self?.lastStopReason = "合盖已自动关闭，开盖后保持关闭。"
            self?.stop()
        }
        render()
        recoverAfterCrash()
    }

    private func helper(recoverOnly: Bool, duration: TimeInterval = sessionDuration) -> Process {
        let task = Process()
        task.executableURL = Bundle.main.executableURL
        task.arguments = [recoverOnly ? "--recover" : "--guard"]
        if !recoverOnly { task.arguments! += ["--duration-seconds", String(Int(duration))] }
        task.standardError = FileHandle.nullDevice
        return task
    }

    private func recoverAfterCrash() {
        // Recovery runs only while no guard owns the session lock.
        let task = helper(recoverOnly: true)
        let output = Pipe()
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = output
        do {
            try task.run()
            task.waitUntilExit()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            if task.terminationStatus != 0 {
                failure = decodeMessages(data).last?.detail ?? "未能恢复上次屏保设置。"
                render()
            } else { failure = nil }
        } catch { failure = error.localizedDescription; render() }
    }

    @objc private func statusClicked(_ sender: Any?) {
        if NSApp.currentEvent?.type == .rightMouseUp { showMenu(); return }
        toggle()
    }

    @objc private func toggle() {
        select(selection.next)
    }

    private func select(_ next: SessionSelection) {
        // Serialize transitions so rapid clicks still count while the previous helper is starting.
        stopSynchronously()
        guard failure == nil else { showFailure(); render(); return }
        if next == .off { render(); return }
        start(next)
    }

    private func start(_ next: SessionSelection) {
        guard guardProcess == nil else { return }
        guard lidMonitor?.isClosed != true else {
            lastStopReason = "盖子已合上，保持关闭。"
            render()
            return
        }
        busy = true
        selection = next
        failure = nil
        lastStopReason = nil
        let task = helper(recoverOnly: false, duration: next.duration!)
        let input = Pipe()
        let output = Pipe()
        task.standardInput = input
        task.standardOutput = output
        controlPipe = input
        eventPipe = output
        eventBuffer = Data()
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil; return }
            DispatchQueue.main.async {
                guard self?.guardProcess === task else { return }
                self?.receive(data)
            }
        }
        task.terminationHandler = { [weak self] task in
            DispatchQueue.main.async {
                guard let self, self.guardProcess === task else { return }
                self.guardProcess = nil
                self.controlPipe?.fileHandleForWriting.closeFile()
                self.controlPipe = nil
                self.eventPipe?.fileHandleForReading.readabilityHandler = nil
                self.eventPipe = nil
                self.expiresAt = nil
                self.selection = .off
                self.busy = false
                if task.terminationReason == .uncaughtSignal || task.terminationStatus != 0 {
                    self.recoverAfterCrash()
                    self.failure = self.failure ?? "保活进程意外退出，会话已结束。"
                }
                self.render()
            }
        }
        do { try task.run(); guardProcess = task }
        catch {
            output.fileHandleForReading.readabilityHandler = nil
            controlPipe = nil
            eventPipe = nil
            busy = false
            selection = .off
            failure = error.localizedDescription
            showFailure()
        }
        render()
    }

    private func decodeMessages(_ data: Data) -> [GuardMessage] {
        data.split(separator: 10).compactMap { try? JSONDecoder().decode(GuardMessage.self, from: Data($0)) }
    }

    private func receive(_ data: Data) {
        eventBuffer.append(data)
        while let end = eventBuffer.firstIndex(of: 10) {
            let line = eventBuffer[..<end]
            eventBuffer.removeSubrange(...end)
            guard let message = try? JSONDecoder().decode(GuardMessage.self, from: Data(line)) else { continue }
            switch message.state {
            case "ready":
                expiresAt = message.expiresAt
                screenSaverPaused = message.screenSaverPaused ?? false
                busy = false
            case "stopped": expiresAt = nil; selection = .off; lastStopReason = message.detail
            case "error": failure = message.detail; expiresAt = nil; selection = .off; showFailure()
            default: break
            }
        }
        render()
    }

    private func stop() {
        selection = .off
        guard guardProcess != nil else { return }
        busy = true
        expiresAt = nil
        // Closing the sole writer also works when the menu bar app crashes.
        controlPipe?.fileHandleForWriting.closeFile()
        controlPipe = nil
        render()
    }

    @objc private func chooseEightHours() { select(.eightHours) }
    @objc private func chooseFourHours() { select(.fourHours) }
    @objc private func turnOff() { select(.off) }

    private func stopSynchronously() {
        let task = guardProcess
        stop()
        task?.waitUntilExit()
        guardProcess = nil
        expiresAt = nil
        selection = .off
        busy = false
        eventPipe?.fileHandleForReading.readabilityHandler = nil
        if let data = eventPipe?.fileHandleForReading.readDataToEndOfFile(),
           let error = decodeMessages(data).last(where: { $0.state == "error" }) {
            failure = error.detail
        }
        eventPipe = nil
        recoverAfterCrash()
    }

    private func render() {
        guard let button = statusItem?.button else { return }
        let presentation = MenuBarPresentation(deadline: expiresAt, busy: busy)
        button.image = CoffeeIcon.image(fillLevel: presentation.fillLevel)
        button.imagePosition = .imageOnly
        button.title = ""
        button.toolTip = failure ?? (active ?
            "保持唤醒中 · \(screenSaverPaused ? "自动屏保已暂停" : "屏保由组织管理，仍可能锁屏") · 左键\(selection.nextAction) · 右键菜单" :
            "\(lastStopReason.map { $0 + " " } ?? "")左键开启 8 小时保活 · 右键查看菜单")
        button.setAccessibilityLabel(active ?
            "保活已开启，杯中液位 \(Int(ceil(presentation.fillLevel * 100)))%；点击\(selection.nextAction)" :
            "保活已关闭；点击开启 8 小时")
    }

    private func showMenu() {
        let menu = NSMenu()
        menu.autoenablesItems = false
        func label(_ text: String) { let item = NSMenuItem(title: text, action: nil, keyEquivalent: ""); item.isEnabled = false; menu.addItem(item) }
        label("醒着 · Awake Eight")
        if busy { label("正在恢复设置…") }
        else if let end = expiresAt {
            let formatter = DateFormatter()
            formatter.dateFormat = "M 月 d 日 HH:mm"
            label("已开启 · \(formatter.string(from: end)) 自动关闭")
            label(selection == .fourHours ? "半杯档 · 4 小时" : "满杯档 · 8 小时")
            label(screenSaverPaused ? "自动屏保已暂停" : "屏保由组织管理，仍可能锁屏")
        } else {
            label("已关闭 · 使用系统原有设置")
            if let lastStopReason { label(lastStopReason) }
        }
        if failure != nil { label("上次操作未完成，点击「查看详情」") }
        menu.addItem(.separator())
        for (title, action, mode) in [
            ("满杯 · 从现在起 8 小时", #selector(chooseEightHours), SessionSelection.eightHours),
            ("半杯 · 从现在起 4 小时", #selector(chooseFourHours), SessionSelection.fourHours),
            ("空杯 · 关闭保活", #selector(turnOff), SessionSelection.off),
        ] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.state = selection == mode ? .on : .off
            menu.addItem(item)
        }
        if failure != nil {
            let detail = NSMenuItem(title: "查看详情", action: #selector(showFailure), keyEquivalent: "")
            detail.target = self
            menu.addItem(detail)
        }
        menu.addItem(.separator())
        label("左键循环：8 小时 → 4 小时 → 关闭")
        label("合盖自动关闭 · 开盖保持关闭")
        label("手动锁屏与组织策略保持有效")
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "退出并恢复设置", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func showFailure() {
        guard !quitting, let failure else { return }
        let alert = NSAlert()
        alert.messageText = "保活操作未完成"
        alert.informativeText = failure
        alert.addButton(withTitle: "知道了")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    @objc private func quitApp() { NSApp.terminate(nil) }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        quitting = true
        stopSynchronously()
        if let failure {
            quitting = false
            let alert = NSAlert()
            alert.messageText = "请检查屏保恢复结果"
            alert.informativeText = failure + "\n恢复记录已保留。重新打开 App 会再次恢复。"
            alert.addButton(withTitle: "返回")
            alert.addButton(withTitle: "仍然退出")
            NSApp.activate(ignoringOtherApps: true)
            if alert.runModal() == .alertFirstButtonReturn { return .terminateCancel }
        }
        return .terminateNow
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMenu()
        return false
    }
}

if CommandLine.arguments.contains("--quit-running") {
    // Update only this app, allowing the existing version to restore its own settings first.
    let running = NSRunningApplication.runningApplications(withBundleIdentifier: "local.awake-eight.menubar")
        .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
    for app in running { _ = app.terminate() }
    let deadline = Date().addingTimeInterval(10)
    while running.contains(where: { !$0.isTerminated }) && Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
    if running.contains(where: { !$0.isTerminated }) {
        fputs("App 未退出，请在咖啡杯菜单选择「退出并恢复设置」。\n", stderr)
        exit(1)
    }
    print("Closed \(running.count) running Awake Eight app(s).")
} else if CommandLine.arguments.contains("--guard") || CommandLine.arguments.contains("--recover") {
    do {
        let duration = try SessionSelection.guardDuration(arguments: CommandLine.arguments)
        runGuard(directory: defaultStateDirectory(), preferences: SystemSaverPreferences(),
                 duration: duration, recoverOnly: CommandLine.arguments.contains("--recover"))
    } catch { emitGuardMessage("error", error.localizedDescription); exit(1) }
} else {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
