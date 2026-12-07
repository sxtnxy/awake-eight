import AppKit

let url = URL(fileURLWithPath: CommandLine.arguments[1])
let image = NSBitmapImageRep(data: try Data(contentsOf: url))!
guard image.pixelsWide == 1024 && image.pixelsHigh == 1024 else {
    fputs("AppIcon.png must be a 1024 x 1024 square.\n", stderr)
    exit(1)
}
// macOS applies the outer icon mask. Transparent padding would create a second background plate.
if image.hasAlpha {
    for y in 0..<image.pixelsHigh {
        for x in 0..<image.pixelsWide {
            guard let color = image.colorAt(x: x, y: y), color.alphaComponent >= 1 else {
                fputs("AppIcon.png must have a fully opaque, full-bleed background.\n", stderr)
                exit(1)
            }
        }
    }
}
print("PASS app icon: square 1024px, opaque full-bleed canvas")
