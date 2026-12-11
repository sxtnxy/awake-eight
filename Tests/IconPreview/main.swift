import AppKit
import Foundation

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
let now = Date(timeIntervalSince1970: 1_000_000)
var selection = SessionSelection.off
for expected in [SessionSelection.eightHours, .off, .eightHours, .off] {
    selection = selection.next
    precondition(selection == expected)
}
let eightHourDuration = try SessionSelection.guardDuration(arguments: ["--guard", "--duration-seconds", "28800"])
precondition(eightHourDuration == 28800)
let defaultDuration = try SessionSelection.guardDuration(arguments: ["--guard"])
precondition(defaultDuration == 28800)
do {
    _ = try SessionSelection.guardDuration(arguments: ["--duration-seconds", "123"])
    preconditionFailure("Invalid preset must be rejected")
} catch { }
let off = MenuBarPresentation(deadline: nil, busy: false, now: now)
let on = MenuBarPresentation(deadline: now.addingTimeInterval(sessionDuration), busy: false, now: now)
let stopping = MenuBarPresentation(deadline: now.addingTimeInterval(sessionDuration), busy: true, now: now)
let expired = MenuBarPresentation(deadline: now.addingTimeInterval(-1), busy: false, now: now)
precondition(off.fillLevel == 0)
precondition(on.fillLevel == 1)
precondition(stopping.fillLevel == 0)
precondition(expired.fillLevel == 0)
let capped = MenuBarPresentation(deadline: now.addingTimeInterval(sessionDuration * 2), busy: false, now: now)
precondition(capped.fillLevel == 1)

let stages = [on, off]

// Render awake and sleeping states to bitmap masks and verify both are bold and clearly distinct.
let stageMasks = stages.map { stage -> [Bool] in
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 96, pixelsHigh: 72,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSColor.white.setFill()
    NSRect(x: 0, y: 0, width: 96, height: 72).fill()
    let icon = CoffeeIcon.image(fillLevel: stage.fillLevel)
    icon.isTemplate = false
    icon.draw(in: NSRect(x: 0, y: 0, width: 96, height: 72))
    NSGraphicsContext.restoreGraphicsState()
    var mask: [Bool] = []
    mask.reserveCapacity(96 * 72)
    for y in 0..<72 {
        for x in 0..<96 {
            let isInk = (bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB)?.redComponent ?? 1) < 0.5
            mask.append(isInk)
        }
    }
    return mask
}
let inkCounts = stageMasks.map { $0.filter { $0 }.count }

let canvas = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 480, pixelsHigh: 240,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: canvas)
NSColor(calibratedWhite: 0.97, alpha: 1).setFill()
NSRect(x: 0, y: 0, width: 480, height: 240).fill()
func drawLabel(_ text: String, x: CGFloat, y: CGFloat, size: CGFloat, color: NSColor = .black) {
    (text as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: [
        .font: NSFont.systemFont(ofSize: size, weight: .medium), .foregroundColor: color])
}
for (index, presentation) in stages.enumerated() {
    let x = CGFloat(index) * 240
    drawLabel(["开启保活", "关闭保活"][index],
              x: x + 64, y: 190, size: 17,
              color: NSColor(calibratedWhite: 0.4, alpha: 1))
    let icon = CoffeeIcon.image(fillLevel: presentation.fillLevel)
    icon.isTemplate = false
    icon.draw(in: NSRect(x: x + 64, y: 91, width: 96, height: 72))
    drawLabel(["充满干劲 · 8 小时", "正在睡觉 · 已关闭"][index], x: x + 52, y: 35, size: 16)
}
NSGraphicsContext.restoreGraphicsState()
let png = canvas.representation(using: .png, properties: [:])!
try png.write(to: output.appendingPathComponent("液位预览-v1.2.png"))
try png.write(to: output.appendingPathComponent("图标预览.png"))

print("Ink counts:", inkCounts)
for count in inkCounts { precondition(count > 800, "Face icon must render bold visible strokes") }
let diff = zip(stageMasks[0], stageMasks[1]).filter { $0 != $1 }.count
precondition(diff > 400, "Awake and sleeping states must be clearly distinct")

var closeEvents = 0
let monitor = LidMonitor(readState: { false }, observeSystem: false)
monitor.start { closeEvents += 1 }
monitor.receive(type: LidMonitor.clamshellChangedMessage, bits: 1)
precondition(closeEvents == 1, "Lid closed without system sleep must stop the session")
monitor.receive(type: LidMonitor.clamshellChangedMessage, bits: 0)
precondition(closeEvents == 1, "Lid reopening must not start or stop another session")

print("PASS 2-state capybara awake/sleeping icon, clamping, stop/expiry; ink counts: \(inkCounts), diff: \(diff)")
print("PASS clamshell event without sleep; lid reopen stays off")
print("PASS 2-state click toggle 8h/off and guard preset validation")
print("Preview: \(output.appendingPathComponent("图标预览.png").path)")
