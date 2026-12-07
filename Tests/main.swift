import Foundation

// Exercise the real session lifecycle against isolated preferences, with real caffeinate children.
final class FilePreferences: SaverPreferences {
    let url: URL
    init(_ path: String) { url = URL(fileURLWithPath: path) }
    func values() -> [String: Int] {
        (try? JSONDecoder().decode([String: Int].self, from: Data(contentsOf: url))) ?? [:]
    }
    var isManaged: Bool { values()["managed"] == 1 }
    func read() -> Int? { values()["idleTime"] }
    func write(_ value: Int?) throws {
        var state = values()
        if state["failDisable"] == 1 && value == 0 { throw AwakeError(message: "injected write failure") }
        state["idleTime"] = value
        try JSONEncoder().encode(state).write(to: url, options: .atomic)
    }
}

let args = CommandLine.arguments
if args[1] == "--inspect-system" {
    let preferences = SystemSaverPreferences()
    print("idleTime=\(String(describing: preferences.read())) managed=\(preferences.isManaged)")
} else {
    let directory = URL(fileURLWithPath: args[2], isDirectory: true)
    let preferences: SaverPreferences = args[1] == "--real-guard" ?
        SystemSaverPreferences() : FilePreferences(args[3])
    let monitor = args[1] == "--real-guard" ? LidMonitor() :
        LidMonitor(readState: { (preferences as! FilePreferences).values()["lidClosed"] == 1 },
                   observeSystem: false)
    runGuard(directory: directory, preferences: preferences, duration: Double(args[4])!,
             recoverOnly: args[1] == "--recover", lidMonitor: monitor)
}
