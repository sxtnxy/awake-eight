import AppKit

enum CoffeeIcon {
    static func image(fillLevel: Double) -> NSImage {
        let level = min(1, max(0, fillLevel))
        let image = NSImage(size: NSSize(width: 20, height: 18), flipped: false) { _ in
            NSColor.black.setStroke()
            NSColor.black.setFill()
            let handle = NSBezierPath()
            handle.lineWidth = 1.35
            handle.move(to: NSPoint(x: 14.5, y: 12.3))
            handle.curve(to: NSPoint(x: 14.4, y: 6.8), controlPoint1: NSPoint(x: 20.0, y: 13.4),
                         controlPoint2: NSPoint(x: 20.0, y: 6.4))
            handle.stroke()

            let cup = NSBezierPath()
            cup.lineWidth = 1.35
            cup.lineJoinStyle = .round
            cup.move(to: NSPoint(x: 2.6, y: 14.2))
            cup.line(to: NSPoint(x: 3.3, y: 6.4))
            cup.curve(to: NSPoint(x: 7.0, y: 3.5), controlPoint1: NSPoint(x: 3.5, y: 4.3),
                      controlPoint2: NSPoint(x: 5.0, y: 3.5))
            cup.line(to: NSPoint(x: 10.8, y: 3.5))
            cup.curve(to: NSPoint(x: 14.5, y: 6.4), controlPoint1: NSPoint(x: 12.9, y: 3.5),
                      controlPoint2: NSPoint(x: 14.3, y: 4.3))
            cup.line(to: NSPoint(x: 15.2, y: 14.2))
            cup.close()
            cup.stroke()

            if level > 0 {
                // Clip the full interior at the remaining-time height; the cup outline stays fixed.
                NSGraphicsContext.saveGraphicsState()
                NSBezierPath(rect: NSRect(x: 0, y: 5.0, width: 20,
                                         height: 7.0 * level)).addClip()
                let coffee = NSBezierPath()
                coffee.move(to: NSPoint(x: 4.25, y: 12.0))
                coffee.line(to: NSPoint(x: 4.8, y: 6.5))
                coffee.curve(to: NSPoint(x: 7.2, y: 5.0), controlPoint1: NSPoint(x: 5.0, y: 5.2),
                             controlPoint2: NSPoint(x: 5.9, y: 5.0))
                coffee.line(to: NSPoint(x: 10.6, y: 5.0))
                coffee.curve(to: NSPoint(x: 13.0, y: 6.5), controlPoint1: NSPoint(x: 11.9, y: 5.0),
                             controlPoint2: NSPoint(x: 12.8, y: 5.2))
                coffee.line(to: NSPoint(x: 13.55, y: 12.0))
                coffee.close()
                coffee.fill()
                NSGraphicsContext.restoreGraphicsState()
            }

            let saucer = NSBezierPath()
            saucer.lineWidth = 1.25
            saucer.lineCapStyle = .round
            saucer.move(to: NSPoint(x: 1.8, y: 1.3))
            saucer.line(to: NSPoint(x: 16.0, y: 1.3))
            saucer.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = level > 0 ?
            "保活已开启，杯中液位 \(Int(ceil(level * 100)))%" : "空杯，保活已关闭"
        return image
    }
}

struct MenuBarPresentation {
    let fillLevel: Double

    init(deadline: Date?, busy: Bool, now: Date = Date()) {
        if !busy, let deadline {
            fillLevel = min(1, max(0, deadline.timeIntervalSince(now) / sessionDuration))
        } else { fillLevel = 0 }
    }
}
