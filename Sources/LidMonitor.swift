import Foundation
import IOKit

final class LidMonitor {
    // IOPM.h: iokit_family_msg(sub_iokit_powermanagement, 0x100).
    static let clamshellChangedMessage: UInt32 = 0xe0034100
    private let readState: () -> Bool?
    private let observeSystem: Bool
    private var notificationPort: IONotificationPortRef?
    private var notifier: io_object_t = 0
    private var timer: DispatchSourceTimer?
    private var onClosed: (() -> Void)?
    private var reportedClosed = false

    init(readState: @escaping () -> Bool? = LidMonitor.readSystemState,
         observeSystem: Bool = true) {
        self.readState = readState
        self.observeSystem = observeSystem
    }

    var isClosed: Bool { readState() == true }

    static func readSystemState() -> Bool? {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return nil }
        defer { IOObjectRelease(root) }
        return IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString,
                                              kCFAllocatorDefault, 0)?.takeRetainedValue() as? Bool
    }

    func start(onClosed: @escaping () -> Void) {
        self.onClosed = onClosed
        if observeSystem, let port = IONotificationPortCreate(kIOMainPortDefault) {
            notificationPort = port
            IONotificationPortSetDispatchQueue(port, .main)
            let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
            if root != 0 {
                defer { IOObjectRelease(root) }
                let result = IOServiceAddInterestNotification(port, root, kIOGeneralInterest,
                    { context, _, type, argument in
                        guard let context else { return }
                        let monitor = Unmanaged<LidMonitor>.fromOpaque(context).takeUnretainedValue()
                        monitor.receive(type: type, bits: UInt(bitPattern: argument))
                    }, Unmanaged.passUnretained(self).toOpaque(), &notifier)
                if result != KERN_SUCCESS { notifier = 0 }
            }
        }
        // Fallback covers delayed IORegistry updates or unavailable interest notifications.
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: .seconds(1))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            self.report(closed: self.isClosed)
        }
        self.timer = timer
        timer.resume()
        report(closed: isClosed)
    }

    func receive(type: UInt32, bits: UInt) {
        guard type == Self.clamshellChangedMessage else { return }
        // Use the event bit immediately: the registry can lag behind the physical lid.
        report(closed: bits & 1 != 0)
    }

    private func report(closed: Bool) {
        if closed && !reportedClosed { onClosed?() }
        reportedClosed = closed
    }

    deinit {
        timer?.cancel()
        if notifier != 0 { IOObjectRelease(notifier) }
        if let port = notificationPort { IONotificationPortDestroy(port) }
    }
}
