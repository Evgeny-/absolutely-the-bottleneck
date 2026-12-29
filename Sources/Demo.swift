// Pictures and the video for the README, with made-up projects in the real windows.
//
// `--demo <folder>` saves the pictures, `--demo-video` writes raw video frames
// to standard output for ffmpeg. See `media/make.sh`.

import SwiftUI

enum Demo {
    static let size = NSSize(width: 880, height: 620)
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

    private static func panel(_ sessions: [Session], servers: Bool = false) -> some View {
        let list = Flag()
        list.on = servers
        return Panel(store: store(sessions), banners: Banners(isAllowed: true), open: { _ in }, openArchive: {}, openSettings: {}, servers: list)
    }

    // MARK: Pictures

    static func savePictures(to dir: String) {
        LoginItem.shared.looks = true
        let all = waiting + finished + working + decisions + idle
        for dark in [false, true] {
            let look = dark ? "dark" : "light"
            save(card(picture(of: panel(all, servers: true), dark), dark), "\(dir)/panel-\(look).png")
            save(card(picture(of: ArchiveView(store: store(all), picked: Picked(), close: {}), dark), dark), "\(dir)/archive-\(look).png")
            save(moods(dark), "\(dir)/moods-\(look).png")
        }
    }

    private static func picture(of view: some View, _ dark: Bool) -> NSBitmapImageRep {
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)).environment(\.controlActiveState, .key))
        host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        host.setFrameSize(host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = host.appearance
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let rep = bitmap(host.bounds.size)
        host.cacheDisplay(in: host.bounds, to: rep)
        return rep
    }

    private static func bitmap(_ size: NSSize) -> NSBitmapImageRep {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale), bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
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

    /// Round corners and a shadow, on nothing, so it fits both of GitHub's themes.
    private static func card(_ rep: NSBitmapImageRep, _ dark: Bool) -> NSBitmapImageRep {
        let edge: CGFloat = 28
        return paint(NSSize(width: rep.size.width + edge * 2, height: rep.size.height + edge * 2)) {
            drawCard(rep, at: NSPoint(x: edge, y: edge), dark: dark)
        }
    }

    private static func drawCard(_ rep: NSBitmapImageRep, at p: NSPoint, dark: Bool = false) {
        let rect = NSRect(origin: p, size: rep.size), shape = NSBezierPath(roundedRect: rect, xRadius: 12, yRadius: 12)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = .black.withAlphaComponent(0.28)
        shadow.shadowBlurRadius = 22
        shadow.shadowOffset = NSSize(width: 0, height: -6)
        shadow.set()
        NSColor.white.setFill()
        shape.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        rep.draw(in: rect)
        NSGraphicsContext.restoreGraphicsState()
        (dark ? NSColor.white.withAlphaComponent(0.18) : .black.withAlphaComponent(0.12)).setStroke()
        shape.lineWidth = 0.5
        shape.stroke()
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

    private static func text(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.lineHeightMultiple = 1.02
        return NSAttributedString(string: s, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .paragraphStyle: style, .kern: size > 24 ? -0.6 : 0,
        ])
    }

    // MARK: Video

    static let length = 27.0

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
        (0, 0, 0), (2.9, 0, 1), (5.9, 1, 1), (8.7, 2, 3), (18.4, 2, 0), (21.2, 1, 0), (22.6, 0, 0),
    ]
    private static let captions: [(from: Double, to: Double, text: String, isBeside: Bool)] = [
        (0.2, 2.5, "Nine agents are working.", false),
        (2.8, 5.4, "One is done.", false),
        (5.8, 8.2, "One needs you.", false),
        (8.6, 11.2, "You're absolutely\nthe bottleneck!", false),
        (12.4, 15.6, "See who\nwaits, and\nfor what.", true),
        (15.8, 17.6, "Limits,\nmemory and\nservers too.", true),
        (17.8, 19.6, "Clear what\nyou have\nseen.", true),
        (20.4, 23.0, "One key opens\nwhoever needs you.", false),
        (23.4, 26.7, "Not the bottleneck\nanymore.", false),
    ]
    private static let presses = [21.0, 22.4]

    static func writeVideo() {
        LoginItem.shared.looks = true
        let rest = working + decisions + idle
        let before = picture(of: panel(waiting + finished + rest), false), after = picture(of: panel(waiting + rest), false)
        let ticker = Ticker()
        ticker.appearance = NSAppearance(named: .aqua)
        ticker.onWidth = { ticker.setFrameSize(NSSize(width: $0, height: 24)) }
        UserDefaults.standard.setVolatileDomain(["look": Look.squares.rawValue], forName: UserDefaults.argumentDomain)
        let out = FileHandle.standardOutput
        for i in 0..<Int(length * fps) {
            autoreleasepool {
                let rep = frame(Double(i) / fps, ticker, before, after)
                out.write(Data(bytes: rep.bitmapData!, count: rep.bytesPerRow * rep.pixelsHigh))
            }
        }
    }

    private static func frame(_ t: Double, _ ticker: Ticker, _ before: NSBitmapImageRep, _ after: NSBitmapImageRep) -> NSBitmapImageRep {
        let now = counts.last { $0.at <= t }!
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
        let zoom = 1 + 2.4 * (1 - smooth(t, 11.2, 0.9) + smooth(t, 19.5, 0.9))
        let bar: CGFloat = 30
        let iconRight: CGFloat = 690
        let iconMid = iconRight - ticker.frame.width / 2
        let far = 1 - (zoom - 1) / 2.4
        let focus = NSPoint(x: iconMid + (size.width / 2 - iconMid) * far, y: size.height - bar / 2)
        // The icon sits above the middle while it is close.
        let place = NSPoint(x: size.width / 2, y: (size.height * 0.62) * (1 - far) + (size.height - bar / 2) * far)

        return paint(size) {
            let c = NSGraphicsContext.current!.cgContext
            NSGradient(colors: [
                NSColor(srgbRed: 0.99, green: 0.90, blue: 0.83, alpha: 1), NSColor(srgbRed: 0.93, green: 0.87, blue: 0.95, alpha: 1),
                NSColor(srgbRed: 0.80, green: 0.87, blue: 0.98, alpha: 1),
            ])!.draw(in: NSRect(origin: .zero, size: size), angle: -35)

            c.saveGState()
            c.translateBy(x: place.x, y: place.y)
            c.scaleBy(x: zoom, y: zoom)
            c.translateBy(x: -focus.x, y: -focus.y)
            NSColor.white.withAlphaComponent(0.55).setFill()
            NSRect(x: -900, y: size.height - bar, width: 2700, height: bar).fill()
            drawStatusItems(from: iconRight + 16, y: size.height - bar / 2)
            c.translateBy(x: iconRight - ticker.frame.width, y: size.height - bar / 2 - 12)
            NSAppearance(named: .aqua)!.performAsCurrentDrawingAppearance { ticker.draw(ticker.bounds) }
            c.restoreGState()

            let shown = min(ease(t, 12.2, 0.25), 1 - ease(t, 19.3, 0.2))
            if shown > 0 {
                c.saveGState()
                c.setAlpha(shown)
                c.beginTransparencyLayer(auxiliaryInfo: nil)
                let rep = t < 18.4 ? before : after
                drawCard(rep, at: NSPoint(x: size.width - rep.size.width - 14, y: size.height - bar - 8 - rep.size.height + (1 - shown) * 8))
                c.endTransparencyLayer()
                c.restoreGState()
            }
            for p in captions { drawCaption(p.text, isBeside: p.isBeside, min(ease(t, p.from, 0.5), 1 - ease(t, p.to, 0.3))) }
            drawKey(min(ease(t, 20.4, 0.4), 1 - ease(t, 23.0, 0.3)), pressed: presses.contains { $0 <= t && t < $0 + 0.18 })
            drawPointer(t, icon: NSPoint(x: iconMid, y: size.height - bar / 2), clear: NSPoint(x: size.width - 14 - 610 + 290, y: 0), panelTop: size.height - bar - 8)
        }
    }

    private static func drawStatusItems(from x: CGFloat, y: CGFloat) {
        var x = x
        for name in ["wifi", "battery.75percent", "magnifyingglass"] {
            let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium).applying(.init(paletteColors: [NSColor(white: 0.13, alpha: 1)]))
            guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config) else { continue }
            image.draw(in: NSRect(x: x, y: y - image.size.height / 2, width: image.size.width, height: image.size.height))
            x += image.size.width + 14
        }
        let clock = text("10:24", 13, .medium, NSColor(white: 0.13, alpha: 1))
        clock.draw(at: NSPoint(x: x, y: y - clock.size().height / 2))
    }

    private static func drawCaption(_ s: String, isBeside: Bool, _ shown: CGFloat) {
        guard shown > 0, let c = NSGraphicsContext.current?.cgContext else { return }
        c.saveGState()
        c.setAlpha(shown)
        var y: CGFloat = isBeside ? 400 : 250
        for line in s.components(separatedBy: "\n") {
            let t = text(line, isBeside ? 32 : 46, .bold, NSColor(srgbRed: 0.13, green: 0.13, blue: 0.18, alpha: 1))
            t.draw(at: NSPoint(x: isBeside ? 34 : (size.width - t.size().width) / 2, y: y - t.size().height - (1 - shown) * 10))
            y -= t.size().height
        }
        c.restoreGState()
    }

    private static func drawKey(_ shown: CGFloat, pressed: Bool) {
        guard shown > 0, let c = NSGraphicsContext.current?.cgContext else { return }
        c.saveGState()
        c.setAlpha(shown)
        let drop: CGFloat = pressed ? 5 : 0
        let r = NSRect(x: size.width / 2 - 38, y: 34 - drop, width: 76, height: 70)
        NSColor(white: 0.62, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: r.minX, y: 26, width: 76, height: 70), xRadius: 14, yRadius: 14).fill()
        NSColor(white: pressed ? 0.93 : 0.99, alpha: 1).setFill()
        NSBezierPath(roundedRect: r, xRadius: 14, yRadius: 14).fill()
        let t = text("F6", 25, .semibold, NSColor(white: 0.2, alpha: 1))
        t.draw(at: NSPoint(x: r.midX - t.size().width / 2, y: r.midY - t.size().height / 2))
        c.restoreGState()
    }

    private static func drawPointer(_ t: Double, icon: NSPoint, clear: NSPoint, panelTop: CGFloat) {
        let shown = min(ease(t, 11.4, 0.2), 1 - ease(t, 19.4, 0.2))
        guard shown > 0, let c = NSGraphicsContext.current?.cgContext else { return }
        // To the icon, over the waiting sessions, to the memory, then to Mark All as Read.
        let start = NSPoint(x: 560, y: 330), list = NSPoint(x: 500, y: 520), memory = NSPoint(x: 700, y: 385), button = NSPoint(x: clear.x, y: panelTop - 137)
        func mix(_ a: NSPoint, _ b: NSPoint, _ f: CGFloat) -> NSPoint { NSPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f) }
        var p = mix(start, icon, smooth(t, 11.4, 0.7))
        p = mix(p, list, smooth(t, 13.0, 0.9))
        p = mix(p, memory, smooth(t, 15.7, 0.9))
        p = mix(p, button, smooth(t, 17.2, 0.9))
        let press = [12.15, 18.35].contains { $0 <= t && t < $0 + 0.15 }
        let image = NSCursor.arrow.image, k: CGFloat = press ? 1.25 : 1.45
        c.saveGState()
        c.setAlpha(shown)
        let hot = NSCursor.arrow.hotSpot
        image.draw(in: NSRect(x: p.x - hot.x * k, y: p.y - (image.size.height - hot.y) * k, width: image.size.width * k, height: image.size.height * k))
        c.restoreGState()
    }
}
