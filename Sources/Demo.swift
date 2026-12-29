// Pictures and the video for the README: the real windows with made-up sessions,
// over a made-up desktop.
//
// `--demo <folder>` saves the pictures, `--demo-video` writes raw video frames
// to standard output for ffmpeg. See `media/make.sh`.

import SwiftUI

enum Demo {
    static let size = NSSize(width: 720, height: 450)
    static let bar: CGFloat = 30
    static let iconRight: CGFloat = 434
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
        session("Flaky checkout test", .waiting, 4, "Retry the test or fix the race?"),
        session("Postgres 18 upgrade", .waiting, 1, "OK to migrate staging?"),
    ]
    static let finished = [session("Dark mode for settings", .finished, 7, "PR #218 is ready")]
    static let working = [
        session("Invoice PDF export", .working, 12),
        session("Release notes", .working, 16),
    ]
    private static let merged = PullRequest(number: 1, isOpen: false, isMerged: true)
    static let idle = [
        session("Rename Customer to Account", .idle, 130, pid: 1, [merged]),
        session("Broken unsubscribe link", .idle, 300, pid: 2, [merged]),
        session("Why did the backup fail?", .idle, 3100, pid: 3),
        session("Webhook retries", .idle, 4600, pid: 4, [merged]),
        session("Faster image uploads", .idle, 400, pid: 5, [PullRequest(number: 2, isOpen: true, isMerged: false)]),
    ]

    static func store(_ sessions: [Session]) -> Store {
        let mb: UInt64 = 1_048_576
        let store = Store()
        store.sessions = sessions
        store.limits = [
            Limit(title: "5-hour limit", used: 62, resets: Calendar.current.date(bySettingHour: 13, minute: 0, second: 0, of: Date())),
            Limit(title: "Weekly limit", used: 38, resets: Calendar.current.nextDate(after: Date() + 86400, matching: DateComponents(hour: 9, weekday: 2), matchingPolicy: .nextTime)),
        ]
        store.use.app = 1400 * mb
        store.use.sessions = 1200 * mb
        store.use.sessionCount = 5
        store.use.servers = [("storefront", 3000, 610), ("api", 8080, 290)].map {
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
    private static func desktop(dark: Bool) -> NSBitmapImageRep {
        let back = Backdrop(frame: NSRect(origin: .zero, size: size))
        back.scene = Scene(isDark: dark, isOpen: true)
        back.scene.ticker.setCounts(waiting: waiting.count, finished: finished.count, working: working.count)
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

        let host = NSHostingController(
            rootView: Panel(
                store: store(waiting + finished + working), banners: Banners(isAllowed: true), open: { _ in }, openArchive: {}, openSettings: {}))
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

    private static func archive(dark: Bool) -> NSBitmapImageRep {
        let view = ArchiveView(store: store(idle), picked: Picked(), close: {}).environment(\.controlActiveState, .key)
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
        for dark in [false, true] {
            let look = dark ? "dark" : "light"
            save(desktop(dark: dark), "\(dir)/panel-\(look).png")
            save(archive(dark: dark), "\(dir)/archive-\(look).png")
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
        let list: [(Mood, String)] = [(.asleep, "Nothing is running"), (.looking(1), "Claude is working"), (.awake, "Claude is waiting for you")]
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

    static let length = 28.4

    /// Eases from 0 to 1 while `t` goes from `start` to `start + length`.
    private static func ease(_ t: Double, _ start: Double, _ length: Double = 0.35) -> CGFloat {
        let x = min(1, max(0, (t - start) / length))
        return CGFloat(1 - pow(1 - x, 3))
    }

    private static func smooth(_ t: Double, _ start: Double, _ length: Double) -> CGFloat {
        let x = min(1, max(0, (t - start) / length))
        return CGFloat(x * x * (3 - 2 * x))
    }

    private static let names: [(at: Double, title: String, color: NSColor)] = [
        (2.4, "Dark mode for settings", .systemBlue), (5.2, "Flaky checkout test", .systemOrange), (8.0, "Postgres 18 upgrade", .systemOrange),
    ]
    /// When each count of waiting and finished sessions begins.
    private static let counts: [(at: Double, waiting: Int, finished: Int)] = [
        (0, 0, 0), (2.7, 0, 1), (5.5, 1, 1), (8.3, 2, 1), (19.3, 1, 1), (20.9, 0, 1), (21.75, 0, 0),
    ]
    private static let captions: [(from: Double, to: Double, text: String)] = [
        (0.2, 2.1, "Claude is working"),
        (2.6, 4.9, "Claude finished"),
        (5.4, 7.7, "Claude is waiting for you"),
        (8.4, 11.0, "You're absolutely\nthe bottleneck!"),
        (16.4, 18.0, "F6 opens the next session"),
    ]
    private static let presses = [18.3, 20.1, 21.7]

    /// A session that F6 opens. The answer is always "yes".
    private struct Chat {
        let at: Double, title: String, text: String, yes: [Double]
        var reply: (at: Double, text: String)?
    }
    private static let chats = [
        Chat(at: 18.35, title: "Flaky checkout test", text: """
            I ran the checkout test 50 times and it failed 6 times. It only fails when two tabs open the same cart at once, so the test is right and the race is real. Both requests read the stock before either of them writes it back, and the last one wins. I looked for real orders with this problem and found none, but nothing in the code prevents it.
            There are two ways to go. Retrying the test takes five minutes and hides the problem. Locking the cart fixes it, but it changes how checkout behaves under load, and I would measure that before the release.
            Should I retry the test or fix the race?
            """, yes: [18.9]),
        Chat(at: 20.15, title: "Postgres 18 upgrade", text: """
            The upgrade works on my copy of the database. All 214 migrations run, and the slowest one takes 11 minutes because it rewrites the whole orders table. Two extensions needed a newer version, and I updated both.
            Before you say yes, there are two things to know. Staging will be down for about 20 minutes. Last night's backup of staging also didn't finish, so if this goes wrong, we can't go back.
            OK to migrate staging?
            """, yes: [20.5]),
        Chat(at: 21.75, title: "Dark mode for settings", text: """
            PR #218 is ready. The settings page now follows the system theme, and you can also pick light or dark by hand. I replaced 46 fixed colors with the ones from the theme. The choice is saved in the browser, so people have to pick it again on every device.
            I left the billing page alone. It uses an old stylesheet, and changing it would touch the invoices too. The logo is still black on black in the dark theme, because I couldn't find a white version of it.
            All checks pass.
            """, yes: [22.1, 25.6], reply: (23.8, "You didn't read any of that, did you?")),
    ]
    private static let click = 12.05

    static func writeVideo() {
        LoginItem.shared.looks = true
        let panel = desktop(dark: true), scene = Scene(isDark: true)
        let out = FileHandle.standardOutput
        for i in 0..<Int(length * fps) {
            autoreleasepool {
                let rep = frame(Double(i) / fps, scene, panel)
                out.write(Data(bytes: rep.bitmapData!, count: rep.bytesPerRow * rep.pixelsHigh))
            }
        }
    }

    private static func frame(_ t: Double, _ scene: Scene, _ panel: NSBitmapImageRep) -> NSBitmapImageRep {
        let now = counts.last { $0.at <= t }!, ticker = scene.ticker
        ticker.setCounts(waiting: now.waiting, finished: now.finished, working: 2)
        ticker.gaze = Int(t / 1.1) % 2 == 0 ? 1 : -1
        ticker.news = nil
        ticker.progress = 0
        if let n = names.last(where: { $0.at <= t && t < $0.at + 2.6 }) {
            ticker.news = .init(session: "", title: n.title, color: n.color, more: 0)
            ticker.progress = min(ease(t, n.at), 1 - ease(t, n.at + 2.2))
        }
        ticker.layoutWidth()

        // Close to the icon at first, then back for the panel.
        let close = 1 - smooth(t, 11.1, 0.9)
        let zoom = 1 + 1.9 * close
        let icon = NSPoint(x: scene.icon.midX, y: scene.icon.midY), middle = NSPoint(x: size.width / 2, y: icon.y)
        func mix(_ a: NSPoint, _ b: NSPoint, _ f: CGFloat) -> NSPoint { NSPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f) }
        let focus = mix(middle, icon, close), place = mix(middle, NSPoint(x: size.width / 2, y: size.height * 0.66), close)

        return paint(size) {
            let c = NSGraphicsContext.current!.cgContext
            scene.drawWallpaper()
            c.saveGState()
            // Closer to the chat for its last two lines.
            let near = 1 + 0.32 * smooth(t, 23.1, 0.7)
            c.translateBy(x: size.width / 2, y: 100)
            c.scaleBy(x: near, y: near)
            c.translateBy(x: -size.width / 2, y: -100)
            if let chat = chats.last(where: { $0.at <= t }) { drawChat(chat, t) }
            c.translateBy(x: place.x, y: place.y)
            c.scaleBy(x: zoom, y: zoom)
            c.translateBy(x: -focus.x, y: -focus.y)
            scene.drawMenuBar()
            c.restoreGState()

            let shown = min(ease(t, click + 0.05, 0.2), 1 - ease(t, 15.9, 0.2))
            if shown > 0 {
                panel.draw(in: NSRect(origin: .zero, size: size), from: .zero, operation: .sourceOver, fraction: shown, respectFlipped: false, hints: nil)
            }
            for p in captions { drawCaption(p.text, min(ease(t, p.from, 0.5), 1 - ease(t, p.to, 0.3))) }
            drawKey(min(ease(t, 16.4, 0.4), 1 - ease(t, 22.7, 0.3)), pressed: presses.contains { $0 <= t && t < $0 + 0.18 })

            // To the icon, and then out of the way.
            var p = mix(NSPoint(x: 330, y: 230), NSPoint(x: scene.icon.minX + 10, y: icon.y - 3), smooth(t, 11.3, 0.7))
            p = mix(p, NSPoint(x: 330, y: 60), smooth(t, 12.5, 0.8))
            drawPointer(p, min(ease(t, 11.3, 0.2), 1 - ease(t, 15.9, 0.2)), pressed: click <= t && t < click + 0.15)
        }
    }

    private static func drawCaption(_ s: String, _ shown: CGFloat) {
        guard shown > 0, let c = NSGraphicsContext.current?.cgContext else { return }
        c.saveGState()
        c.setAlpha(shown)
        var y: CGFloat = 200
        for line in s.components(separatedBy: "\n") {
            let t = text(line, 36, .semibold, .white)
            t.draw(at: NSPoint(x: (size.width - t.size().width) / 2, y: y - t.size().height - (1 - shown) * 10))
            y -= t.size().height
        }
        c.restoreGState()
    }

    private static func drawChat(_ chat: Chat, _ t: Double) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        func fill(_ r: NSRect, _ white: CGFloat, _ radius: CGFloat) {
            NSColor(white: white, alpha: 1).setFill()
            NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill()
        }
        let ink = NSColor(white: 1, alpha: 0.88)
        let window = NSRect(x: 100, y: 92, width: 520, height: 306), left = window.minX + 22, width = window.width - 44
        c.saveGState()
        defer { c.restoreGState() }
        c.setAlpha(ease(t, chat.at, 0.15))

        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -10), blur: 30, color: NSColor(white: 0, alpha: 0.5).cgColor)
        fill(window, 0.13, 12)
        c.restoreGState()
        for (i, color) in [NSColor.systemRed, .systemYellow, .systemGreen].enumerated() {
            color.setFill()
            NSBezierPath(ovalIn: NSRect(x: window.minX + 14 + CGFloat(i) * 20, y: window.maxY - 25, width: 12, height: 12)).fill()
        }
        let title = text(chat.title, 13, .semibold, ink)
        title.draw(at: NSPoint(x: window.midX - title.size().width / 2, y: window.maxY - 19 - title.size().height / 2))

        // What is being typed.
        let field = NSRect(x: window.minX + 14, y: window.minY + 14, width: window.width - 28, height: 36)
        fill(field, 0.2, 10)
        let typed = chat.yes.first { $0 <= t && t < $0 + 0.4 }.map { String("yes".prefix(1 + Int((t - $0) / 0.1))) }
        let line = typed.map { text($0, 14, .regular, ink) } ?? text("Reply", 14, .regular, NSColor(white: 1, alpha: 0.35))
        line.draw(at: NSPoint(x: field.minX + 12, y: field.midY - line.size().height / 2))

        // The messages end above the field, so a long one runs out of the window at the top.
        var messages: [(at: Double, text: String, mine: Bool)] = [(0, chat.text, false)]
        messages += chat.yes.map { ($0 + 0.4, "yes", true) }
        if let reply = chat.reply { messages.append((reply.at, reply.text, false)) }
        c.clip(to: NSRect(x: window.minX, y: field.maxY + 6, width: window.width, height: window.maxY - 38 - field.maxY - 6))
        var y = field.maxY + 14
        for m in messages.sorted(by: { $0.at > $1.at }) where m.at <= t {
            let shown = ease(t, m.at, 0.25), body = NSMutableAttributedString(attributedString: text(m.text, 14, .regular, ink))
            let style = NSMutableParagraphStyle()
            style.lineSpacing = 3
            style.paragraphSpacing = 9
            body.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: body.length))
            let area = body.boundingRect(with: NSSize(width: width, height: 2000), options: .usesLineFragmentOrigin)
            let h = ceil(area.height), w = ceil(area.width)
            c.saveGState()
            c.setAlpha(shown * ease(t, chat.at, 0.15))
            if m.mine {
                fill(NSRect(x: left + width - w - 24, y: y, width: w + 24, height: h + 12), 0.26, 12)
                body.draw(with: NSRect(x: left + width - w - 12, y: y + 6, width: w + 2, height: h), options: .usesLineFragmentOrigin)
            } else {
                body.draw(with: NSRect(x: left, y: y, width: width, height: h), options: .usesLineFragmentOrigin)
            }
            c.restoreGState()
            y += (h + (m.mine ? 26 : 14)) * shown
        }
        // Fades the line that is cut at the top.
        let top = NSRect(x: window.minX, y: window.maxY - 66, width: window.width, height: 28)
        NSGradient(starting: NSColor(white: 0.13, alpha: 0), ending: NSColor(white: 0.13, alpha: 1))?.draw(in: top, angle: 90)
    }

    private static func drawKey(_ shown: CGFloat, pressed: Bool) {
        guard shown > 0, let c = NSGraphicsContext.current?.cgContext else { return }
        c.saveGState()
        c.setAlpha(shown)
        let r = NSRect(x: size.width / 2 - 31, y: pressed ? 18 : 22, width: 62, height: 54)
        NSColor(white: 0.08, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: r.minX, y: 15, width: 62, height: 54), xRadius: 12, yRadius: 12).fill()
        NSColor(white: pressed ? 0.24 : 0.29, alpha: 1).setFill()
        NSBezierPath(roundedRect: r, xRadius: 12, yRadius: 12).fill()
        let t = text("F6", 20, .semibold, .white)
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
            scene.drawMenuBar()
        }
    }

    /// A made-up desktop: a wallpaper and a menu bar.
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

        func drawMenuBar() {
            guard let c = NSGraphicsContext.current?.cgContext else { return }
            (isDark ? NSColor.black.withAlphaComponent(0.25) : .white.withAlphaComponent(0.35)).setFill()
            NSRect(x: -900, y: size.height - bar, width: 2700, height: bar).fill()
            let y = size.height - bar / 2
            var x = drawSymbol("apple.logo", 18, y) + 16
            for (i, title) in ["Finder", "File", "Edit", "View"].enumerated() {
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
            let t = text(s, 13, weight, ink)
            t.draw(at: NSPoint(x: x, y: y - t.size().height / 2))
            return x + t.size().width
        }

        private static func color(_ hex: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        }
    }
}
