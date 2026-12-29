// Pictures and the video for the README: the real windows with made-up sessions,
// over a made-up desktop.
//
// `--demo <folder>` saves the pictures, `--demo-video` writes raw video frames
// to standard output for ffmpeg. See `media/make.sh`.

import SwiftUI

enum Demo {
    static let size = NSSize(width: 880, height: 620)
    static let bar: CGFloat = 30
    static let iconRight: CGFloat = 594
    static let scale: CGFloat = 2
    static let fps = 30.0

    // MARK: Made-up sessions

    private static func session(
        _ title: String, _ kind: Kind, _ minutes: Double, _ detail: String = "", pid: Int32 = 0, _ pulls: [PullRequest] = []
    ) -> Session {
        Session(
            id: title, pid: pid, title: title, kind: kind, detail: detail, since: Date() - minutes * 60 - 5,
            eventKey: 0, isSettled: true, isRead: false, pulls: pulls)
    }

    static let waiting = [
        session("Flaky checkout test", .waiting, 12, "Retry the test, or fix the race in the cart?"),
        session("Postgres 18 upgrade", .waiting, 34, "OK to run the migration on staging?"),
    ]
    static let finished = [
        session("Dark mode for settings", .finished, 3, "PR #218 is open, all checks pass"),
        session("Slow search on orders", .finished, 21, "Added an index: 1.9 s is now 40 ms"),
        session("Invoice PDF export", .finished, 48, "Works for all three templates"),
    ]
    static let working = [
        session("Rate limits for the public API", .working, 2),
        session("Move cron jobs to a queue", .working, 9),
        session("Release notes for 4.2", .working, 16),
    ]
    static let decisions = [session("New login page", .decision, 75, "Pick one of the two layouts")]
    private static let merged = PullRequest(number: 1, isOpen: false, isMerged: true)
    private static let open = PullRequest(number: 2, isOpen: true, isMerged: false)
    static let idle = [
        session("Rename Customer to Account", .idle, 130, pid: 1, [merged, merged]),
        session("Fix the broken unsubscribe link", .idle, 300, pid: 2, [merged]),
        session("Upgrade to TypeScript 7", .idle, 1500, pid: 3, [merged, merged, merged]),
        session("Why did the nightly backup fail?", .idle, 3100, pid: 4),
        session("Webhook retries with backoff", .idle, 4600, pid: 5, [merged]),
        session("Try a new icon set", .idle, 8800, pid: 6, [PullRequest(number: 3, isOpen: false, isMerged: false)]),
        session("Faster image uploads", .idle, 55, pid: 7, [open]),
        session("Translate the emails to Spanish", .idle, 400, pid: 8, [open]),
    ]

    static func store(_ sessions: [Session]) -> Store {
        let mb: UInt64 = 1_048_576
        let store = Store()
        store.sessions = sessions
        store.limits = [
            Limit(title: "5-hour limit", used: 62, resets: Calendar.current.date(bySettingHour: 13, minute: 0, second: 0, of: Date())),
            Limit(title: "Weekly limit", used: 38, resets: Calendar.current.nextDate(after: Date() + 86400, matching: DateComponents(hour: 9, weekday: 2), matchingPolicy: .nextTime)),
        ]
        store.use.app = 2300 * mb
        store.use.sessions = 3900 * mb
        store.use.sessionCount = 17
        store.use.servers = [("storefront", 3000, 910), ("admin", 5173, 640), ("api", 8080, 380), ("docs", 4321, 210)].map {
            ServerGroup(folder: "/" + $0.0, name: $0.0, ports: [$0.1], memory: $0.2 * mb)
        }
        for (i, s) in idle.enumerated() { store.use.memoryOf[s.pid] = UInt64(110 + (i * 37) % 60) * mb }
        return store
    }

    // MARK: Real windows

    /// Pictures of this app's own windows need no permission to record the screen. The newer
    /// way to take them always does, so this one is looked up by name.
    private static func shot(_ windows: [NSWindow], in rect: CGRect) -> NSBitmapImageRep? {
        typealias Take = @convention(c) (CGRect, CFArray, UInt32) -> Unmanaged<CGImage>?
        guard let take = unsafeBitCast(dlsym(dlopen(nil, RTLD_NOW), "CGWindowListCreateImageFromArray"), to: Take?.self) else { return nil }
        var ids = windows.map { UnsafeRawPointer(bitPattern: UInt($0.windowNumber)) }
        guard let image = take(rect, CFArrayCreate(nil, &ids, ids.count, nil), 0)?.takeRetainedValue() else { return nil }
        let rep = NSBitmapImageRep(cgImage: image)
        rep.size = NSSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
        return rep
    }

    private static func wait(_ seconds: Double) { RunLoop.current.run(until: Date() + seconds) }

    /// The whole desktop with the panel open, as macOS draws it.
    private static func desktop(_ sessions: [Session], servers: Bool = false, dark: Bool = true) -> NSBitmapImageRep {
        let back = Backdrop(frame: NSRect(origin: .zero, size: size))
        back.scene = Scene(isDark: dark, isOpen: true)
        back.scene.ticker.setCounts(
            waiting: sessions.filter { $0.kind == .waiting }.count, finished: sessions.filter { $0.kind == .finished }.count, working: 3)
        let screen = NSScreen.screens[0].frame
        let window = NSWindow(
            contentRect: NSRect(origin: NSPoint(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2), size: size),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = back
        window.level = .floating
        window.ignoresMouseEvents = true
        window.orderFrontRegardless()

        let list = Flag()
        list.on = servers
        let host = NSHostingController(
            rootView: Panel(
                store: store(sessions), banners: Banners(isAllowed: true), open: { _ in }, openArchive: {}, openSettings: {}, servers: list))
        host.sizingOptions = .preferredContentSize
        let popover = NSPopover()
        popover.animates = false
        popover.behavior = .applicationDefined
        popover.appearance = window.appearance
        popover.contentViewController = host
        popover.show(relativeTo: back.scene.icon.insetBy(dx: 0, dy: -1), of: back, preferredEdge: .minY)
        wait(0.6)
        let place = CGRect(origin: CGPoint(x: window.frame.minX, y: screen.maxY - window.frame.maxY), size: size)
        let rep = host.view.window.flatMap { shot([$0, window], in: place) }
        popover.close()
        window.close()
        return rep ?? bitmap(size)
    }

    /// Looks like the window you work in without taking the keyboard from you.
    private final class ActiveWindow: NSWindow {
        @objc(_hasActiveAppearance) func hasActiveAppearance() -> Bool { true }
        override var isKeyWindow: Bool { true }
        override var isMainWindow: Bool { true }
    }

    private static func archive(_ sessions: [Session], dark: Bool) -> NSBitmapImageRep {
        let view = ArchiveView(store: store(sessions), picked: Picked(), close: {}).environment(\.controlActiveState, .key)
        let window = ActiveWindow(contentViewController: NSHostingController(rootView: view))
        window.isReleasedWhenClosed = false
        window.title = "Archive Sessions"
        window.styleMask = [.titled, .closable]
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.level = .floating
        window.center()
        window.orderFrontRegardless()
        wait(0.6)
        let rep = shot([window], in: .null)
        window.close()
        return rep ?? bitmap(size)
    }

    // MARK: Pictures

    static func savePictures(to dir: String) {
        LoginItem.shared.looks = true
        let all = waiting + finished + working + decisions + idle
        for dark in [false, true] {
            let look = dark ? "dark" : "light"
            save(desktop(all, servers: true, dark: dark), "\(dir)/panel-\(look).png")
            save(archive(all, dark: dark), "\(dir)/archive-\(look).png")
            save(moods(dark), "\(dir)/moods-\(look).png")
        }
    }

    private static func bitmap(_ size: NSSize) -> NSBitmapImageRep {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale), bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            .retagging(with: .sRGB)!
        rep.size = size
        return rep
    }

    private static func paint(_ size: NSSize, _ run: () -> Void) -> NSBitmapImageRep {
        let rep = bitmap(size)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        run()
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    private static func moods(_ dark: Bool) -> NSBitmapImageRep {
        let ink: NSColor = dark ? .white : NSColor(white: 0.13, alpha: 1)
        let list: [(Mood, String)] = [(.asleep, "All quiet"), (.looking(1), "Claude is working"), (.awake, "Claude waits for you")]
        return paint(NSSize(width: 720, height: 128)) {
            for (i, (mood, label)) in list.enumerated() {
                let x = 120 + CGFloat(i) * 240
                Logo.draw(mood, at: NSPoint(x: x - 45, y: 42), scale: 5, body: ink)
                let t = text(label, 15, .regular, dark ? NSColor(white: 0.7, alpha: 1) : NSColor(white: 0.4, alpha: 1))
                t.draw(at: NSPoint(x: x - t.size().width / 2, y: 8))
            }
        }
    }

    private static func save(_ rep: NSBitmapImageRep, _ path: String) {
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }

    static func text(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.lineHeightMultiple = 1.02
        return NSAttributedString(string: s, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .paragraphStyle: style, .kern: size > 24 ? -0.6 : 0,
        ])
    }

    // MARK: Video

    static let length = 27.4

    /// Eases from 0 to 1 while `t` goes from `start` to `start + length`.
    private static func ease(_ t: Double, _ start: Double, _ length: Double = 0.35) -> CGFloat {
        let x = min(1, max(0, (t - start) / length))
        return CGFloat(1 - pow(1 - x, 3))
    }

    private static func smooth(_ t: Double, _ start: Double, _ length: Double) -> CGFloat {
        let x = min(1, max(0, (t - start) / length))
        return CGFloat(x * x * (3 - 2 * x))
    }

    private struct Name { let at, hold: Double; let title: String; let color: NSColor; var more = 0 }
    private static let names = [
        Name(at: 2.6, hold: 2.0, title: "Dark mode for settings", color: .systemBlue),
        Name(at: 5.6, hold: 2.0, title: "Flaky checkout test", color: .systemOrange),
        Name(at: 8.4, hold: 1.5, title: "Postgres 18 upgrade", color: .systemOrange, more: 2),
    ]
    /// When each count of waiting and finished sessions begins.
    private static let counts: [(at: Double, waiting: Int, finished: Int)] = [
        (0, 0, 0), (2.9, 0, 1), (5.9, 1, 1), (8.7, 2, 3), (18.4, 2, 0), (21.8, 1, 0), (23.2, 0, 0),
    ]
    private static let captions: [(from: Double, to: Double, text: String)] = [
        (0.2, 2.5, "Nine sessions, all busy."),
        (2.8, 5.4, "One just finished."),
        (5.8, 8.2, "This one has a question."),
        (8.6, 11.2, "You're absolutely\nthe bottleneck!"),
        (21.0, 23.8, "Press F6, answer, repeat."),
        (24.2, 27.1, "OK, back to Reddit."),
    ]
    private static let presses = [21.6, 23.0]
    /// Clicks on the icon, on the servers, and on Mark All as Read.
    private static let clicks = [12.15, 15.4, 18.3]

    static func writeVideo() {
        LoginItem.shared.looks = true
        let rest = working + decisions + idle
        let panels = [
            desktop(waiting + finished + rest), desktop(waiting + finished + rest, servers: true), desktop(waiting + rest, servers: true),
        ]
        let scene = Scene(isDark: true)
        let out = FileHandle.standardOutput
        for i in 0..<Int(length * fps) {
            autoreleasepool {
                let rep = frame(Double(i) / fps, scene, panels)
                out.write(Data(bytes: rep.bitmapData!, count: rep.bytesPerRow * rep.pixelsHigh))
            }
        }
    }

    private static func frame(_ t: Double, _ scene: Scene, _ panels: [NSBitmapImageRep]) -> NSBitmapImageRep {
        let now = counts.last { $0.at <= t }!, ticker = scene.ticker
        ticker.setCounts(waiting: now.waiting, finished: now.finished, working: 3)
        ticker.gaze = Int(t / 1.1) % 2 == 0 ? 1 : -1
        ticker.news = nil
        ticker.progress = 0
        if let n = names.last(where: { $0.at <= t && t < $0.at + $0.hold + 0.7 }) {
            ticker.news = .init(session: "", title: n.title, color: n.color, more: n.more)
            ticker.progress = min(ease(t, n.at), 1 - ease(t, n.at + n.hold + 0.35))
        }
        ticker.layoutWidth()

        // Close to the icon at first, back for the panel, and close again for the end.
        let close = 1 - smooth(t, 11.2, 0.9) + smooth(t, 20.1, 0.9)
        let zoom = 1 + 2.4 * close
        let icon = NSPoint(x: scene.icon.midX, y: scene.icon.midY), middle = NSPoint(x: size.width / 2, y: icon.y)
        func mix(_ a: NSPoint, _ b: NSPoint, _ f: CGFloat) -> NSPoint { NSPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f) }
        let focus = mix(middle, icon, close), place = mix(middle, NSPoint(x: size.width / 2, y: size.height * 0.62), close)

        return paint(size) {
            let c = NSGraphicsContext.current!.cgContext
            scene.drawWallpaper()
            c.saveGState()
            c.translateBy(x: place.x, y: place.y)
            c.scaleBy(x: zoom, y: zoom)
            c.translateBy(x: -focus.x, y: -focus.y)
            scene.drawWindows()
            c.restoreGState()

            let shown = min(ease(t, 12.2, 0.2), 1 - ease(t, 19.9, 0.2))
            if shown > 0 {
                let rep = panels[t < clicks[1] + 0.1 ? 0 : t < clicks[2] + 0.1 ? 1 : 2]
                rep.draw(in: NSRect(origin: .zero, size: size), from: .zero, operation: .sourceOver, fraction: shown, respectFlipped: false, hints: nil)
            }
            for p in captions { drawCaption(p.text, min(ease(t, p.from, 0.5), 1 - ease(t, p.to, 0.3))) }
            drawKey(min(ease(t, 21.0, 0.4), 1 - ease(t, 23.8, 0.3)), pressed: presses.contains { $0 <= t && t < $0 + 0.18 })

            let start = NSPoint(x: 470, y: 330), servers = NSPoint(x: icon.x + 112, y: 331), read = NSPoint(x: icon.x - 14, y: 442)
            var p = mix(start, NSPoint(x: scene.icon.minX + 10, y: icon.y), smooth(t, 11.4, 0.7))
            p = mix(p, servers, smooth(t, 14.2, 1.0))
            p = mix(p, read, smooth(t, 17.2, 0.9))
            drawPointer(p, min(ease(t, 11.4, 0.2), 1 - ease(t, 19.9, 0.2)), pressed: clicks.contains { $0 <= t && t < $0 + 0.15 })
        }
    }

    private static func drawCaption(_ s: String, _ shown: CGFloat) {
        guard shown > 0, let c = NSGraphicsContext.current?.cgContext else { return }
        c.saveGState()
        c.setAlpha(shown)
        var y: CGFloat = 250
        for line in s.components(separatedBy: "\n") {
            let t = text(line, 42, .semibold, .white)
            t.draw(at: NSPoint(x: (size.width - t.size().width) / 2, y: y - t.size().height - (1 - shown) * 10))
            y -= t.size().height
        }
        c.restoreGState()
    }

    private static func drawKey(_ shown: CGFloat, pressed: Bool) {
        guard shown > 0, let c = NSGraphicsContext.current?.cgContext else { return }
        c.saveGState()
        c.setAlpha(shown)
        let r = NSRect(x: size.width / 2 - 38, y: pressed ? 65 : 70, width: 76, height: 70)
        NSColor(white: 0.08, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: r.minX, y: 62, width: 76, height: 70), xRadius: 14, yRadius: 14).fill()
        NSColor(white: pressed ? 0.24 : 0.29, alpha: 1).setFill()
        NSBezierPath(roundedRect: r, xRadius: 14, yRadius: 14).fill()
        let t = text("F6", 25, .semibold, .white)
        t.draw(at: NSPoint(x: r.midX - t.size().width / 2, y: r.midY - t.size().height / 2))
        c.restoreGState()
    }

    private static func drawPointer(_ p: NSPoint, _ shown: CGFloat, pressed: Bool) {
        guard shown > 0, let c = NSGraphicsContext.current?.cgContext else { return }
        let image = NSCursor.arrow.image, hot = NSCursor.arrow.hotSpot, k: CGFloat = pressed ? 1.15 : 1.35
        c.saveGState()
        c.setAlpha(shown)
        image.draw(in: NSRect(x: p.x - hot.x * k, y: p.y - (image.size.height - hot.y) * k, width: image.size.width * k, height: image.size.height * k))
        c.restoreGState()
    }

    // MARK: Desktop

    private final class Backdrop: NSView {
        var scene = Scene(isDark: true)
        override func draw(_ dirty: NSRect) {
            scene.drawWallpaper()
            scene.drawWindows()
        }
    }

    /// A made-up desktop: a wallpaper, a menu bar and an editor.
    private final class Scene {
        let isDark, isOpen: Bool
        let ticker = Ticker()
        var icon: NSRect { NSRect(x: iconRight - ticker.frame.width, y: size.height - bar / 2 - 12, width: ticker.frame.width, height: 24) }
        private var ink: NSColor { isDark ? NSColor(white: 1, alpha: 0.86) : NSColor(white: 0.1, alpha: 1) }

        init(isDark: Bool, isOpen: Bool = false) {
            (self.isDark, self.isOpen) = (isDark, isOpen)
            UserDefaults.standard.setVolatileDomain(["look": Look.squares.rawValue], forName: UserDefaults.argumentDomain)
            ticker.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
            ticker.onWidth = { [ticker] in ticker.setFrameSize(NSSize(width: $0, height: 24)) }
            ticker.layoutWidth()
        }

        func drawWallpaper() {
            let spots: [(CGFloat, CGFloat, CGFloat, UInt32)] = isDark
                ? [(0.05, 0.0, 0.75, 0xC2543A), (0.95, 0.1, 0.7, 0x1F5F9E), (0.75, 1.05, 0.8, 0x5A2C82), (0.15, 0.95, 0.6, 0x2B2A6B)]
                : [(0.05, 0.0, 0.75, 0xFFB48A), (0.95, 0.1, 0.7, 0x8EC5F7), (0.75, 1.05, 0.8, 0xD9C2F5), (0.15, 0.95, 0.6, 0xF9D7E3)]
            Self.color(isDark ? 0x2A2050 : 0xEBDDF0).setFill()
            NSRect(origin: .zero, size: size).fill()
            for (x, y, r, hex) in spots {
                let p = NSPoint(x: x * size.width, y: y * size.height), color = Self.color(hex)
                NSGradient(starting: color, ending: color.withAlphaComponent(0))!.draw(fromCenter: p, radius: 0, toCenter: p, radius: r * size.width, options: [])
            }
        }

        func drawWindows() {
            guard let c = NSGraphicsContext.current?.cgContext else { return }
            drawEditor(NSRect(x: 36, y: 34, width: 640, height: 420))
            (isDark ? NSColor.black.withAlphaComponent(0.25) : .white.withAlphaComponent(0.35)).setFill()
            NSRect(x: -900, y: size.height - bar, width: 2700, height: bar).fill()
            let y = size.height - bar / 2
            var x = drawSymbol("apple.logo", 18, y) + 16
            for (i, title) in ["Editor", "File", "Edit", "View", "Go", "Window", "Help"].enumerated() {
                x = drawLabel(title, i == 0 ? .bold : .regular, x, y) + 18
            }
            x = iconRight + 20
            for name in ["wifi", "battery.75percent", "magnifyingglass", "switch.2"] { x = drawSymbol(name, x, y) + 17 }
            _ = drawLabel("Tue 29 Dec  10:24", .medium, x, y)

            if isOpen {
                ink.withAlphaComponent(0.18).setFill()
                NSBezierPath(roundedRect: icon.insetBy(dx: -9, dy: 0), xRadius: 12, yRadius: 12).fill()
            }
            c.saveGState()
            c.translateBy(x: icon.minX, y: icon.minY)
            ticker.effectiveAppearance.performAsCurrentDrawingAppearance { ticker.draw(ticker.bounds) }
            c.restoreGState()
        }

        private func drawSymbol(_ name: String, _ x: CGFloat, _ y: CGFloat) -> CGFloat {
            let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium).applying(.init(paletteColors: [ink]))
            guard let i = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config) else { return x }
            i.draw(in: NSRect(x: x, y: y - i.size.height / 2, width: i.size.width, height: i.size.height))
            return x + i.size.width
        }

        private func drawLabel(_ s: String, _ weight: NSFont.Weight, _ x: CGFloat, _ y: CGFloat) -> CGFloat {
            let t = Demo.text(s, 13, weight, ink)
            t.draw(at: NSPoint(x: x, y: y - t.size().height / 2))
            return x + t.size().width
        }

        private func drawEditor(_ r: NSRect) {
            let shape = NSBezierPath(roundedRect: r, xRadius: 14, yRadius: 14)
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = .black.withAlphaComponent(0.4)
            shadow.shadowBlurRadius = 24
            shadow.shadowOffset = NSSize(width: 0, height: -8)
            shadow.set()
            Self.color(isDark ? 0x1D1F27 : 0xFFFFFF).setFill()
            shape.fill()
            NSGraphicsContext.restoreGraphicsState()
            for (i, hex) in [UInt32(0xFF5F57), 0xFEBC2E, 0x28C840].enumerated() {
                Self.color(hex).setFill()
                NSBezierPath(ovalIn: NSRect(x: r.minX + 14 + CGFloat(i) * 20, y: r.maxY - 25, width: 12, height: 12)).fill()
            }
            _ = drawLabel("cart.ts", .medium, r.minX + 88, r.maxY - 19)
            for (i, line) in Self.code.components(separatedBy: "\n").enumerated() {
                let y = r.maxY - 60 - CGFloat(i) * 17.5
                text("\(i + 1)").draw(at: NSPoint(x: r.minX + 18, y: y))
                text(line, isCode: true).draw(at: NSPoint(x: r.minX + 48, y: y))
            }
        }

        private func text(_ s: String, isCode: Bool = false) -> NSAttributedString {
            let t = NSMutableAttributedString(string: s, attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular), .foregroundColor: ink.withAlphaComponent(isCode ? 0.85 : 0.3),
            ])
            guard isCode else { return t }
            let colors: [(String, UInt32, UInt32)] = [
                ("\\b(import|from|export|async|function|const|await|return|for|of|if|throw|new)\\b", 0xFF7AB2, 0xAD3DA4),
                ("\\b[a-zA-Z]+(?=\\()", 0x7FC8FF, 0x2D64B3), ("\\b\\d+\\b", 0xF5C971, 0x9A5B00),
                ("\"[^\"]*\"", 0x9BD88A, 0x2E7D32), ("//.*", 0x7F8592, 0x8A8F98),
            ]
            for (pattern, dark, light) in colors {
                for m in try! NSRegularExpression(pattern: pattern).matches(in: s, range: NSRange(location: 0, length: t.length)) {
                    t.addAttribute(.foregroundColor, value: Self.color(isDark ? dark : light), range: m.range)
                }
            }
            return t
        }

        private static func color(_ hex: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        }

        private static let code = """
            import { db } from "./db"
            import { priceOf } from "./prices"

            export async function checkout(cartId: string) {
              const cart = await db.carts.find(cartId)
              if (cart.items.length === 0) {
                throw new Error("The cart is empty")
              }

              // Two tabs can check out the same cart.
              const lock = await db.lock(cartId, 30)
              let total = 0
              for (const item of cart.items) {
                total += priceOf(item) * item.count
              }

              const order = await db.orders.create({
                cartId,
                total,
              })
              await lock.release()
            """
    }
}
