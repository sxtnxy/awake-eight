import AppKit

enum CoffeeIcon {
    /// Draws a goofy, chunky Capybara (水豚) face with unmistakable 2-state contrast:
    /// - Active (`fillLevel > 0`): SOLID FILLED capybara head + yuzu + ✦ with bold punched-out energetic face.
    /// - Off (`fillLevel == 0`): HOLLOW OUTLINE capybara head peacefully sleeping with closed eyes and floating Z.
    static func image(fillLevel: Double) -> NSImage {
        let level = min(1, max(0, fillLevel))
        let image = NSImage(size: NSSize(width: 24, height: 18), flipped: false) { _ in
            NSColor.black.setFill()
            NSColor.black.setStroke()

            // Anchor head position identically in both states so clicking never jitters.
            let cx: CGFloat = 9.5
            let cy: CGFloat = 7.6
            let rx: CGFloat = 8.4
            let ry: CGFloat = 6.5

            if level > 0 {
                // === ON: SOLID FILLED CAPYBARA ===
                drawCapybaraEars(cx: cx, cy: cy, rx: rx, ry: ry, filled: true, lineWidth: 1.35)

                let head = capybaraHeadPath(cx: cx, cy: cy, rx: rx, ry: ry)
                head.fill()

                // Solid little yuzu balanced cleanly on top of the head (with a crisp 1pt separation halo).
                drawFilledHeadYuzu(cx: cx, baseY: cy + ry + 0.15)

                // Punch out crisp, bold, goofy-cute awake eyes and capybara snout (works in Light & Dark menu bars).
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current?.compositingOperation = .destinationOut
                NSColor.black.setFill()
                NSColor.black.setStroke()

                // Big bright goofy wide-set eyes.
                for sign in [-1.0, 1.0] {
                    let ex = cx + CGFloat(sign) * 4.15
                    let ey = cy + 1.65
                    NSBezierPath(ovalIn: NSRect(x: ex - 1.55, y: ey - 1.75, width: 3.1, height: 3.5)).fill()
                }

                // Bold punched-out capybara nose + happy "ω" mouth.
                drawCapybaraSnout(cx: cx, noseY: cy - 0.75, happy: true, lineWidth: 1.45)
                NSGraphicsContext.restoreGraphicsState()

                // Tiny dark pupils inside the bright eyes for extra goofy-cute personality.
                NSColor.black.setFill()
                for sign in [-1.0, 1.0] {
                    let ex = cx + CGFloat(sign) * 4.15
                    let ey = cy + 1.55
                    NSBezierPath(ovalIn: NSRect(x: ex - 0.65, y: ey - 0.75, width: 1.3, height: 1.5)).fill()
                }

                // Crisp 4-point energy sparkle at upper-right.
                drawSparkle(cx: 20.9, cy: 13.8, radius: 2.85)
            } else {
                // === OFF: HOLLOW OUTLINE SLEEPING CAPYBARA ===
                drawCapybaraEars(cx: cx, cy: cy, rx: rx, ry: ry, filled: false, lineWidth: 1.3)

                let head = capybaraHeadPath(cx: cx, cy: cy, rx: rx, ry: ry)
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current?.compositingOperation = .destinationOut
                NSColor.black.setFill()
                head.fill()
                NSGraphicsContext.restoreGraphicsState()

                NSColor.black.setStroke()
                NSColor.black.setFill()
                head.lineWidth = 1.3
                head.lineJoinStyle = .round
                head.stroke()

                // Chill zen closed sleeping eyes.
                drawSleepingEyes(cx: cx, y: cy + 1.6, spacing: 4.15, halfW: 1.75, depth: 1.45)

                // Relaxed sleeping capybara snout.
                drawCapybaraSnout(cx: cx, noseY: cy - 0.9, happy: false, lineWidth: 1.25)

                // Floating "Z" at upper-right.
                let zPath = NSBezierPath()
                zPath.lineWidth = 1.5
                zPath.lineCapStyle = .round
                zPath.lineJoinStyle = .round
                zPath.move(to: NSPoint(x: 18.8, y: 16.4))
                zPath.line(to: NSPoint(x: 22.6, y: 16.4))
                zPath.line(to: NSPoint(x: 18.8, y: 12.5))
                zPath.line(to: NSPoint(x: 22.7, y: 12.5))
                zPath.stroke()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = level > 0 ?
            "水豚充满干劲，保活已开启" : "水豚正在睡觉，保活已关闭"
        return image
    }

    /// Chunky, slightly boxy-cheeked loaf silhouette distinctive to capybaras.
    private static func capybaraHeadPath(cx: CGFloat, cy: CGFloat, rx: CGFloat, ry: CGFloat) -> NSBezierPath {
        let p = NSBezierPath()
        let top = NSPoint(x: cx, y: cy + ry)
        let right = NSPoint(x: cx + rx, y: cy - ry * 0.14)
        let bottom = NSPoint(x: cx, y: cy - ry)
        let left = NSPoint(x: cx - rx, y: cy - ry * 0.14)

        p.move(to: top)
        p.curve(to: right,
                controlPoint1: NSPoint(x: cx + rx * 0.68, y: cy + ry * 0.98),
                controlPoint2: NSPoint(x: cx + rx * 0.98, y: cy + ry * 0.56))
        p.curve(to: bottom,
                controlPoint1: NSPoint(x: cx + rx * 1.02, y: cy - ry * 0.84),
                controlPoint2: NSPoint(x: cx + rx * 0.62, y: cy - ry))
        p.curve(to: left,
                controlPoint1: NSPoint(x: cx - rx * 0.62, y: cy - ry),
                controlPoint2: NSPoint(x: cx - rx * 1.02, y: cy - ry * 0.84))
        p.curve(to: top,
                controlPoint1: NSPoint(x: cx - rx * 0.98, y: cy + ry * 0.56),
                controlPoint2: NSPoint(x: cx - rx * 0.68, y: cy + ry * 0.98))
        p.close()
        return p
    }

    /// Tiny cute rounded capybara ears tucked slightly wider on the crown.
    private static func drawCapybaraEars(cx: CGFloat, cy: CGFloat, rx: CGFloat, ry: CGFloat,
                                         filled: Bool, lineWidth: CGFloat) {
        for sign in [-1.0, 1.0] {
            let ex = cx + CGFloat(sign) * (rx * 0.72)
            let ey = cy + ry * 0.78
            let ear = NSBezierPath(ovalIn: NSRect(x: ex - 1.85, y: ey - 1.65, width: 3.7, height: 3.3))
            if filled {
                ear.fill()
            } else {
                ear.lineWidth = lineWidth
                ear.stroke()
            }
        }
    }

    /// Solid little yuzu balanced cleanly on top of the filled capybara head with a crisp gap so its shape pops.
    private static func drawFilledHeadYuzu(cx: CGFloat, baseY: CGFloat) {
        let halo = NSBezierPath(ovalIn: NSRect(x: cx - 2.65, y: baseY - 0.55, width: 5.3, height: 4.1))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.compositingOperation = .destinationOut
        NSColor.black.setFill()
        halo.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSColor.black.setFill()
        NSColor.black.setStroke()
        let yuzu = NSBezierPath(ovalIn: NSRect(x: cx - 2.15, y: baseY, width: 4.3, height: 3.1))
        yuzu.fill()

        // Tiny perky leaf tip sticking gently to the upper-right.
        let leaf = NSBezierPath()
        leaf.lineWidth = 1.15
        leaf.lineCapStyle = .round
        leaf.move(to: NSPoint(x: cx, y: baseY + 3.05))
        leaf.curve(to: NSPoint(x: cx + 2.05, y: baseY + 3.65),
                   controlPoint1: NSPoint(x: cx + 0.7, y: baseY + 3.7),
                   controlPoint2: NSPoint(x: cx + 1.5, y: baseY + 3.75))
        leaf.stroke()
    }

    /// Signature capybara blunt nose + vertical philtrum + goofy "ω" (awake) or zen gentle smile (sleeping).
    private static func drawCapybaraSnout(cx: CGFloat, noseY: CGFloat, happy: Bool, lineWidth: CGFloat) {
        let nose = NSBezierPath(roundedRect: NSRect(x: cx - 1.6, y: noseY - 0.55, width: 3.2, height: 1.55),
                                xRadius: 0.75, yRadius: 0.75)
        nose.fill()

        let stem = NSBezierPath()
        stem.lineWidth = lineWidth
        stem.lineCapStyle = .round
        stem.move(to: NSPoint(x: cx, y: noseY - 0.45))
        stem.line(to: NSPoint(x: cx, y: noseY - 2.0))
        stem.stroke()

        let mouth = NSBezierPath()
        mouth.lineWidth = lineWidth
        mouth.lineCapStyle = .round
        mouth.lineJoinStyle = .round
        if happy {
            mouth.move(to: NSPoint(x: cx - 2.65, y: noseY - 2.1))
            mouth.curve(to: NSPoint(x: cx, y: noseY - 1.9),
                        controlPoint1: NSPoint(x: cx - 1.9, y: noseY - 3.65),
                        controlPoint2: NSPoint(x: cx - 0.55, y: noseY - 3.45))
            mouth.curve(to: NSPoint(x: cx + 2.65, y: noseY - 2.1),
                        controlPoint1: NSPoint(x: cx + 0.55, y: noseY - 3.45),
                        controlPoint2: NSPoint(x: cx + 1.9, y: noseY - 3.65))
        } else {
            mouth.move(to: NSPoint(x: cx - 2.0, y: noseY - 2.25))
            mouth.curve(to: NSPoint(x: cx + 2.0, y: noseY - 2.25),
                        controlPoint1: NSPoint(x: cx - 0.9, y: noseY - 2.95),
                        controlPoint2: NSPoint(x: cx + 0.9, y: noseY - 2.95))
        }
        mouth.stroke()
    }

    /// Relaxed zen closed capybara eyes.
    private static func drawSleepingEyes(cx: CGFloat, y: CGFloat, spacing: CGFloat, halfW: CGFloat, depth: CGFloat) {
        for sign in [-1.0, 1.0] {
            let ex = cx + CGFloat(sign) * spacing
            let eye = NSBezierPath()
            eye.lineWidth = 1.45
            eye.lineCapStyle = .round
            eye.move(to: NSPoint(x: ex - halfW, y: y))
            eye.curve(to: NSPoint(x: ex + halfW, y: y),
                      controlPoint1: NSPoint(x: ex - halfW * 0.45, y: y - depth),
                      controlPoint2: NSPoint(x: ex + halfW * 0.45, y: y - depth))
            eye.stroke()
        }
    }

    /// Crisp 4-point energy sparkle.
    private static func drawSparkle(cx: CGFloat, cy: CGFloat, radius r: CGFloat) {
        let inner = r * 0.30
        let p = NSBezierPath()
        p.move(to: NSPoint(x: cx, y: cy + r))
        p.curve(to: NSPoint(x: cx + r, y: cy),
                controlPoint1: NSPoint(x: cx + inner * 0.4, y: cy + inner),
                controlPoint2: NSPoint(x: cx + inner, y: cy + inner * 0.4))
        p.curve(to: NSPoint(x: cx, y: cy - r),
                controlPoint1: NSPoint(x: cx + inner, y: cy - inner * 0.4),
                controlPoint2: NSPoint(x: cx + inner * 0.4, y: cy - inner))
        p.curve(to: NSPoint(x: cx - r, y: cy),
                controlPoint1: NSPoint(x: cx - inner * 0.4, y: cy - inner),
                controlPoint2: NSPoint(x: cx - inner, y: cy - inner * 0.4))
        p.curve(to: NSPoint(x: cx, y: cy + r),
                controlPoint1: NSPoint(x: cx - inner, y: cy + inner * 0.4),
                controlPoint2: NSPoint(x: cx - inner * 0.4, y: cy + inner))
        p.close()
        p.fill()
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
