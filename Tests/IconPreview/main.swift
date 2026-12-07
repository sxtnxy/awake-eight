import AppKit
import Foundation

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
let now = Date(timeIntervalSince1970: 1_000_000)
var selection = SessionSelection.off
for expected in [SessionSelection.eightHours, .fourHours, .off, .eightHours, .fourHours, .off] {
    selection = selection.next
    precondition(selection == expected)
}
let fourHourDuration = try SessionSelection.guardDuration(arguments: ["--guard", "--duration-seconds", "14400"])
precondition(fourHourDuration == 14400)
let defaultDuration = try SessionSelection.guardDuration(arguments: ["--guard"])
precondition(defaultDuration == 28800)
do {
    _ = try SessionSelection.guardDuration(arguments: ["--duration-seconds", "123"])
    preconditionFailure("Invalid preset must be rejected")
} catch { }
let halfCup = MenuBarPresentation(deadline: now.addingTimeInterval(fourHourDuration), busy: false, now: now)
precondition(halfCup.fillLevel == 0.5)
let halfCupLater = MenuBarPresentation(deadline: now.addingTimeInterval(7200), busy: false, now: now)
precondition(halfCupLater.fillLevel == 0.25)
let off = MenuBarPresentation(deadline: nil, busy: false, now: now)
let on = MenuBarPresentation(deadline: now.addingTimeInterval(sessionDuration), busy: false, now: now)
let stopping = MenuBarPresentation(deadline: now.addingTimeInterval(sessionDuration), busy: true, now: now)
let expired = MenuBarPresentation(deadline: now.addingTimeInterval(-1), busy: false, now: now)
precondition(off.fillLevel == 0)
precondition(on.fillLevel == 1)
precondition(stopping.fillLevel == 0)
precondition(expired.fillLevel == 0)
let levels = [1.0, 0.75, 0.5, 0.25, 0.0]
let stages = levels.map { level in
    MenuBarPresentation(deadline: now.addingTimeInterval(sessionDuration * level), busy: false, now: now)
}
for (index, stage) in stages.enumerated() { precondition(stage.fillLevel == levels[index]) }
let capped = MenuBarPresentation(deadline: now.addingTimeInterval(sessionDuration * 2), busy: false, now: now)
precondition(capped.fillLevel == 1)

// Count the actual rendered ink: a stale full-cup drawing would fail this monotonicity check.
let inkCounts = stages.map { stage -> Int in
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 80, pixelsHigh: 72,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSColor.white.setFill()
    NSRect(x: 0, y: 0, width: 80, height: 72).fill()
    let icon = CoffeeIcon.image(fillLevel: stage.fillLevel)
    icon.isTemplate = false
    icon.draw(in: NSRect(x: 0, y: 0, width: 80, height: 72))
    NSGraphicsContext.restoreGraphicsState()
    var count = 0
    for y in 0..<72 {
        for x in 0..<80 {
            if let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
               color.redComponent < 0.5 { count += 1 }
        }
    }
    return count
}
for index in 1..<inkCounts.count { precondition(inkCounts[index] < inkCounts[index - 1]) }

var closeEvents = 0
let monitor = LidMonitor(readState: { false }, observeSystem: false)
monitor.start { closeEvents += 1 }
monitor.receive(type: LidMonitor.clamshellChangedMessage, bits: 1)
precondition(closeEvents == 1, "Lid closed without system sleep must stop the session")
monitor.receive(type: LidMonitor.clamshellChangedMessage, bits: 0)
precondition(closeEvents == 1, "Lid reopening must not start or stop another session")

let canvas = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1000, pixelsHigh: 240,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: canvas)
NSColor(calibratedWhite: 0.97, alpha: 1).setFill()
NSRect(x: 0, y: 0, width: 1000, height: 240).fill()
func drawLabel(_ text: String, x: CGFloat, y: CGFloat, size: CGFloat, color: NSColor = .black) {
    (text as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: [
        .font: NSFont.systemFont(ofSize: size, weight: .medium), .foregroundColor: color])
}
for (index, presentation) in stages.enumerated() {
    let x = CGFloat(index) * 200
    drawLabel(["刚开启", "剩余 75%", "剩余 50%", "剩余 25%", "到期关闭"][index],
              x: x + 28, y: 190, size: 17,
              color: NSColor(calibratedWhite: 0.4, alpha: 1))
    let icon = CoffeeIcon.image(fillLevel: presentation.fillLevel)
    icon.isTemplate = false
    icon.draw(in: NSRect(x: x + 28, y: 91, width: 80, height: 72))
    drawLabel(index == 4 ? "空杯 · 已关闭" : "液位随时间下降", x: x + 28, y: 35, size: 16)
}
NSGraphicsContext.restoreGraphicsState()
let png = canvas.representation(using: .png, properties: [:])!
try png.write(to: output.appendingPathComponent("液位预览-v1.2.png"))
try png.write(to: output.appendingPathComponent("图标预览.png"))
print("PASS liquid levels 100/75/50/25/0%, clamping, stop/expiry; rendered ink decreases: \(inkCounts)")
print("PASS clamshell event without sleep; lid reopen stays off")
print("PASS repeated click cycle 8h/4h/off, guard preset validation, half-cup countdown")
print("Preview: \(output.appendingPathComponent("液位预览-v1.2.png").path)")
