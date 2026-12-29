// `--check <folder>` saves pictures of the icon and the panel, tries the real
// ones on screen and quits. With `--pictures` it stops after the pictures,
// with `--banners` it only sends two test notifications.

import AppKit
import Carbon.HIToolbox
import SwiftUI

extension App {
    /// Two in a row from one session: both have to show up and make a sound.
    private func checkBanners(then done: @escaping () -> Void) {
        store.onChange = {} // Or it takes the test banners away as read.
        for i in 0...1 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 4) {
                self.banners.post([Session(
                    id: "check", pid: 0, title: "Test notification \(i + 1) of 2", kind: .finished,
                    detail: "Bottleneck can reach you", since: Date(), eventKey: Double(i), isSettled: true, isRead: false)])
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
            self.banners.remove { session, _ in session == "check" }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: done)
        }
    }

    func check() {
        if CommandLine.arguments.contains("--banners") {
            banners.start()
            return DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.checkBanners { NSApp.terminate(nil) } }
        }
        let dir = CommandLine.arguments.last!
        let ticker = Ticker()
        ticker.frame = NSRect(x: 0, y: 0, width: 30, height: 24)
        ticker.onWidth = { ticker.setFrameSize(NSSize(width: $0, height: 24)) }
        ticker.setCounts(waiting: 1, finished: 7, working: 2)
        var frames: [(String, CGFloat)] = []
        func save(_ name: String) {
            self.picture(of: ticker, to: "\(dir)/icon-\(name).png")
            frames.append((name, ticker.frame.width))
        }
        func at(_ s: Double, _ run: @escaping () -> Void) {
            DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: run)
        }
        // Every look, in every state.
        let look = Prefs.look
        for l in Look.allCases {
            UserDefaults.standard.set(l.rawValue, forKey: "look")
            for (i, n) in [(1, 3, 2), (0, 3, 2), (2, 0, 2), (4, 12, 2), (0, 0, 0), (0, 1, 0)].enumerated() {
                ticker.setCounts(waiting: n.0, finished: n.1, working: n.2)
                ticker.layoutWidth()
                for name in [NSAppearance.Name.darkAqua, .aqua] {
                    ticker.appearance = NSAppearance(named: name)
                    save("\(l.rawValue)-\(i)-\(name == .aqua ? "light" : "dark")")
                }
                ticker.appearance = nil
            }
        }
        UserDefaults.standard.set(look.rawValue, forKey: "look")
        ticker.setCounts(waiting: 1, finished: 7, working: 2)
        ticker.layoutWidth()
        save("rest")
        at(0.5) {
            ticker.show(.init(session: "", title: "Rate limits for the public API and its docs", color: .systemOrange))
        }
        at(0.6) { save("moving") }
        at(1.2) { save("name") }
        at(1.4) { ticker.show(.init(session: "", title: "Dark mode", color: .systemBlue, more: 1)) }
        at(2.0) { save("more") }
        at(2 + Prefs.nameSeconds + 0.8) {
            save("after")
            print(frames)
        }
        let store = self.store
        banners.start()
        at(1) { store.refreshDetails() }
        at(5.5) {
            // Sample limits, so the pictures show that part too.
            if store.limits.isEmpty {
                store.limits = [
                    Limit(title: "5-hour limit", used: 24, resets: Date() + 9000),
                    Limit(title: "Weekly limit", used: 83, resets: Date() + 250_000),
                ]
            }
            for dark in [false, true] {
                let look = dark ? "dark" : "light"
                self.shoot(Panel(store: store, banners: self.banners, open: { _ in }, openArchive: {}, openSettings: {}), dark, "\(dir)/panel-\(look).png")
                self.shoot(SettingsView(banners: Banners()), dark, "\(dir)/settings-\(look).png")
                self.shoot(ArchiveView(store: store, picked: Picked(), close: {}), dark, "\(dir)/archive-\(look).png")
                LoginItem.shared.looks = false
                self.shoot(Panel(store: store, banners: self.banners, open: { _ in }, openArchive: {}, openSettings: {}), dark, "\(dir)/panel-login-\(look).png")
                LoginItem.shared.looks = nil
                for (name, allowed) in [("unasked", nil), ("blocked", false)] as [(String, Bool?)] {
                    let banners = Banners(isAllowed: allowed)
                    self.shoot(Panel(store: store, banners: banners, open: { _ in }, openArchive: {}, openSettings: {}), dark, "\(dir)/panel-\(name)-\(look).png")
                }
            }
        }
        // A long list has to scroll instead of growing past the screen.
        let long = Store()
        for (kind, count) in [(Kind.waiting, 2), (.finished, 11), (.working, 9), (.decision, 4)] {
            for i in 0..<count {
                let detail = String(repeating: "What came out of it and what is left to do. ", count: kind == .waiting ? 5 : 2)
                long.sessions.append(Session(
                    id: "\(kind)\(i)", pid: 0, title: "Session \(i) with a name that is long enough", kind: kind,
                    detail: detail, since: Date() - Double(i * 700), eventKey: 0, isSettled: true, isRead: false))
            }
        }
        at(5.6) {
            (long.use, long.limits) = (store.use, store.limits)
            let hover = Flag()
            hover.on = true
            self.shoot(
                Row(action: {}, trailing: "11m", dismiss: "Mark as Read", hover: hover) { Dot(kind: .finished); Text("Under the pointer"); Spacer() }
                    .font(.system(size: 13)).frame(width: 324).padding(8), false, "\(dir)/row-hover.png")
            self.shoot(Panel(store: long, banners: self.banners, open: { _ in }, openArchive: {}, openSettings: {}), false, "\(dir)/panel-long.png")
            print("long list:", NSHostingView(rootView: Panel(store: long, banners: self.banners, open: { _ in }, openArchive: {}, openSettings: {})).fittingSize)
        }
        if CommandLine.arguments.contains("--pictures") { return at(6) { NSApp.terminate(nil) } }
        // The real icon and panel, on screen for a moment.
        at(6) {
            self.click()
            at(0.6) {
                print("panel opens:", self.popover.isShown, self.popover.contentSize)
                print("icon:", self.item.button!.window!.frame, "visible:", self.item.button!.window!.occlusionState.contains(.visible))
                self.click()
                self.ticker.show(.init(session: "", title: "Check of the longest name that can fit here", color: .systemBlue, more: 2))
                at(0.8) { print("icon with a name:", self.item.button!.window!.frame, "visible:", self.item.button!.window!.occlusionState.contains(.visible)) }
            }
        }
        // The shortcut, pressed the way macOS reports it.
        at(7.7) {
            var pressed = 0
            Hotkey.shared.onPress = { pressed += 1 }
            var event: EventRef?
            CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed), 0, 0, &event)
            SendEventToEventTarget(event, GetApplicationEventTarget())
            print("shortcut:", Hotkey.shared.name ?? "none", "taken:", Hotkey.shared.isTaken, "arrived:", pressed == 1)
        }
        // Opening the server list has to grow the panel.
        at(8) {
            let list = Flag()
            let panel = Panel(store: store, banners: self.banners, open: { _ in }, openArchive: {}, openSettings: {}, servers: list)
            let host = NSHostingController(rootView: panel)
            host.sizingOptions = .preferredContentSize
            self.popover.contentViewController = host
            self.popover.show(relativeTo: self.item.button!.bounds, of: self.item.button!, preferredEdge: .minY)
            at(0.5) {
                let before = self.popover.contentSize
                func offset() -> CGFloat {
                    self.popover.contentViewController!.view.window!.frame.midX - self.item.button!.window!.frame.midX
                }
                print("panel off the icon's center:", offset())
                self.ticker.setCounts(waiting: 28, finished: 28, working: 1)
                at(0.4) { print("after the icon grew:", offset(), self.item.button!.window!.frame.width) }
                list.on = true
                at(0.5) {
                    print("servers open:", before, "->", self.popover.contentSize)
                    self.shoot(panel, false, "\(dir)/panel-servers.png")
                    self.showSettings()
                }
            }
        }
        at(10) {
            let w = NSApp.windows.first { $0.title == "Settings" }
            print("settings:", w?.frame ?? .zero, "visible:", w?.isVisible ?? false, "key:", w?.isKeyWindow ?? false)
            self.shoot(SettingsView(banners: self.banners), false, "\(dir)/settings-now.png")
            print("notifications allowed:", self.banners.isAllowed == true)
            self.checkBanners { NSApp.terminate(nil) }
        }
    }

    private func shoot(_ view: some View, _ dark: Bool, _ path: String) {
        let v = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        v.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        v.setFrameSize(v.fittingSize)
        v.layoutSubtreeIfNeeded()
        picture(of: v, to: path)
    }

    private func picture(of view: NSView, to path: String) {
        let window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
        let old = view.superview
        window.contentView = view
        window.appearance = view.appearance
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        view.effectiveAppearance.performAsCurrentDrawingAppearance {
            NSColor.windowBackgroundColor.setFill()
            view.bounds.fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        window.contentView = nil
        old?.addSubview(view)
    }
}
