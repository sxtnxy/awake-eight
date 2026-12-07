#!/usr/bin/env python3
"""Exercise the shipping click handler with isolated helper preferences and no desktop input."""
from pathlib import Path
import os
import subprocess
import tempfile

project = Path(__file__).resolve().parent.parent
build = project / 'build-tests' / 'controller'
build.mkdir(parents=True, exist_ok=True)
app_source = (project / 'Sources/main.swift').read_text()
controller, _ = app_source.split('\nif CommandLine.arguments.contains("--quit-running") {', 1)
preferences = (project / 'Tests/main.swift').read_text().split('\nlet args = CommandLine.arguments', 1)[0]
harness = r'''
extension AppDelegate {
    func verifyClickController(_ preferences: FilePreferences, directory: URL) {
        func check(_ condition: Bool, _ message: String) {
            precondition(condition, message)
            print("PASS " + message)
        }
        func waitUntilStarted() {
            let timeout = Date().addingTimeInterval(10)
            while (busy || expiresAt == nil) && Date() < timeout {
                RunLoop.current.run(until: Date().addingTimeInterval(0.02))
            }
            check(!busy && expiresAt != nil && failure == nil, "helper became ready without error")
        }
        func expect(_ mode: SessionSelection, seconds: Double, level: Double) {
            waitUntilStarted()
            check(selection == mode, "selected expected preset")
            let remaining = expiresAt!.timeIntervalSinceNow
            check(abs(remaining - seconds) < 5, "actual helper deadline matches \(Int(seconds)) seconds")
            let presentation = MenuBarPresentation(deadline: expiresAt, busy: busy)
            check(abs(presentation.fillLevel - level) < 0.001, "rendered liquid starts at \(Int(level * 100)) percent")
        }
        func expectOff() {
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
            check(selection == .off && expiresAt == nil && guardProcess == nil,
                  "off state has no remaining helper or deadline")
            check(preferences.read() == 300 && !FileManager.default.fileExists(atPath:
                  directory.appendingPathComponent("session.plist").path),
                  "off state restores original preferences and removes the journal")
        }

        toggle()
        expect(.eightHours, seconds: 28800, level: 1)
        toggle()
        expect(.fourHours, seconds: 14400, level: 0.5)
        toggle()
        expectOff()

        // Do not pump the main run loop between actions: callbacks from old helpers remain queued.
        toggle(); toggle()
        expect(.fourHours, seconds: 14400, level: 0.5)
        toggle()
        expectOff()
        toggle(); toggle(); toggle()
        expectOff()
        print("PASS shipping click handler: normal cycle, rapid double-click, rapid triple-click")
    }
}

let directory = URL(fileURLWithPath: ProcessInfo.processInfo.environment["AWAKE_CONTROLLER_TEST_DIR"]!)
let preferences = FilePreferences(directory.appendingPathComponent("preferences.json").path)
if CommandLine.arguments.contains("--guard") || CommandLine.arguments.contains("--recover") {
    let duration = try SessionSelection.guardDuration(arguments: CommandLine.arguments)
    runGuard(directory: directory, preferences: preferences, duration: duration,
             recoverOnly: CommandLine.arguments.contains("--recover"),
             lidMonitor: LidMonitor(readState: { false }, observeSystem: false))
} else {
    try preferences.write(300)
    let controller = AppDelegate()
    withExtendedLifetime(controller) {
        controller.verifyClickController(preferences, directory: directory)
    }
}
'''
(build / 'main.swift').write_text(controller + '\n' + preferences + '\n' + harness)
executable = build / 'ControllerTest'
subprocess.run([
    'xcrun', 'swiftc', '-swift-version', '5', '-module-cache-path', str(project / '.module-cache'),
    str(project / 'Sources/Session.swift'), str(project / 'Sources/SessionSelection.swift'),
    str(project / 'Sources/LidMonitor.swift'), str(project / 'Sources/CoffeeIcon.swift'),
    str(build / 'main.swift'), '-framework', 'AppKit', '-framework', 'IOKit', '-o', str(executable),
], check=True)
with tempfile.TemporaryDirectory(prefix='awake-controller-', dir=build) as directory:
    environment = dict(os.environ, AWAKE_CONTROLLER_TEST_DIR=directory)
    subprocess.run([str(executable)], env=environment, check=True, timeout=45)
