// The creature that peeks out of the menu bar.

import AppKit

enum Mood {
    /// Nothing is working and there is nothing new for you.
    case asleep
    /// Sessions are working (it looks to a side, -1 or 1) or have finished (0).
    case looking(CGFloat)
    /// A session waits for you.
    case awake
}

enum Logo {
    static let size = NSSize(width: 18, height: 14)

    static func draw(_ mood: Mood, at origin: NSPoint, scale: CGFloat = 1, body: NSColor = .labelColor, eyes: [NSColor?] = [nil, nil]) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        c.saveGState()
        c.translateBy(x: origin.x, y: origin.y)
        c.scaleBy(x: scale, y: scale)
        c.beginTransparencyLayer(auxiliaryInfo: nil)

        let head = NSBezierPath()
        head.move(to: NSPoint(x: 1.5, y: 0))
        head.line(to: NSPoint(x: 16.5, y: 0))
        head.curve(to: NSPoint(x: 18, y: 1.5), controlPoint1: NSPoint(x: 17.4, y: 0), controlPoint2: NSPoint(x: 18, y: 0.6))
        head.curve(to: NSPoint(x: 9, y: 14), controlPoint1: NSPoint(x: 18, y: 9.6), controlPoint2: NSPoint(x: 14.6, y: 14))
        head.curve(to: NSPoint(x: 0, y: 1.5), controlPoint1: NSPoint(x: 3.4, y: 14), controlPoint2: NSPoint(x: 0, y: 9.6))
        head.curve(to: NSPoint(x: 1.5, y: 0), controlPoint1: NSPoint(x: 0, y: 0.6), controlPoint2: NSPoint(x: 0.6, y: 0))
        body.setFill()
        head.fill()

        for (i, x) in [CGFloat(5.7), 12.3].enumerated() {
            let center = NSPoint(x: x, y: 6)
            switch mood {
            case .asleep:
                let lid = NSBezierPath()
                lid.appendArc(withCenter: NSPoint(x: x, y: 6.9), radius: 2, startAngle: 205, endAngle: 335)
                lid.lineWidth = 1.2
                lid.lineCapStyle = .round
                cut(c, eyes[i]) { lid.stroke() }
            case .looking(let side):
                eye(c, center, white: NSSize(width: 4.8, height: 5.2), pupil: 1.35, dx: side * 0.95, dy: 0, body, eyes[i])
            case .awake:
                eye(c, center, white: NSSize(width: 5.4, height: 6.4), pupil: 1.5, dx: 0, dy: 0.5, body, eyes[i])
            }
        }
        c.endTransparencyLayer()
        c.restoreGState()
    }

    private static func eye(
        _ c: CGContext, _ p: NSPoint, white: NSSize, pupil r: CGFloat, dx: CGFloat, dy: CGFloat, _ body: NSColor, _ color: NSColor?
    ) {
        cut(c, color) {
            NSBezierPath(ovalIn: NSRect(x: p.x - white.width / 2, y: p.y - white.height / 2, width: white.width, height: white.height)).fill()
        }
        body.setFill()
        NSBezierPath(ovalIn: NSRect(x: p.x + dx - r, y: p.y + dy - r, width: r * 2, height: r * 2)).fill()
    }

    /// Cuts a hole in the body, or paints it when a color is given.
    private static func cut(_ c: CGContext, _ color: NSColor?, _ draw: () -> Void) {
        c.saveGState()
        if color == nil { c.setBlendMode(.clear) }
        (color ?? .black).set()
        draw()
        c.restoreGState()
    }

    /// The app's own icon, 1024 px.
    static func appIcon() -> NSBitmapImageRep {
        let px = 1024
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
        NSColor(srgbRed: 0.96, green: 0.95, blue: 0.92, alpha: 1).setFill()
        tile.fill()
        tile.addClip()
        let scale: CGFloat = 34
        draw(
            .awake, at: NSPoint(x: 512 - 9 * scale, y: 100), scale: scale,
            body: NSColor(srgbRed: 0.14, green: 0.15, blue: 0.18, alpha: 1),
            eyes: [NSColor(srgbRed: 1, green: 0.62, blue: 0.2, alpha: 1), NSColor(srgbRed: 0.35, green: 0.65, blue: 1, alpha: 1)])
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }
}
