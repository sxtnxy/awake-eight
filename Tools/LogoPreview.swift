import AppKit

let source = URL(fileURLWithPath: CommandLine.arguments[1])
let target = URL(fileURLWithPath: CommandLine.arguments[2])
// For .app inputs use the system-rendered icon, including the platform mask.
let icon = source.pathExtension == "app" ? NSWorkspace.shared.icon(forFile: source.path) :
    NSImage(contentsOf: source)!
let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 512, pixelsHigh: 512,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
let dark = CommandLine.arguments.dropFirst(3).contains("--dark")
(dark ? NSColor(calibratedRed: 0.10, green: 0.10, blue: 0.13, alpha: 1) :
    NSColor(calibratedWhite: 0.95, alpha: 1)).setFill()
NSRect(x: 0, y: 0, width: 512, height: 512).fill()
icon.draw(in: NSRect(x: 0, y: 0, width: 512, height: 512))
NSGraphicsContext.restoreGraphicsState()
try bitmap.representation(using: .png, properties: [:])!.write(to: target)
