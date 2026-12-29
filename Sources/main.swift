// You're absolutely the bottleneck! Shows what your Claude desktop sessions need from you.

import AppKit
import OSLog
import SwiftUI

private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "bottleneck", category: "news")

final class App: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    let store = Store()
    let banners = Banners()
    let ticker = Ticker()
    let popover = NSPopover()
    private var settings: NSWindow?
    private let archive = ArchiveWindow()
    private var looks = 0
    var item: NSStatusItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        Prefs.register()
        item = NSStatusBar.system.statusItem(withLength: 30)
        item.autosaveName = "bottleneck"
        let button = item.button!
        button.target = self
        button.action = #selector(click)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        ticker.frame = button.bounds
        ticker.autoresizingMask = [.width, .height]
        ticker.onWidth = { [weak self] in self?.item.length = $0 }
        let center = NotificationCenter.default
        center.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.ticker.layoutWidth()
        }
        // An open panel has to follow the icon when it changes size or place.
        for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
            center.addObserver(forName: name, object: button.window, queue: .main) { [weak self] _ in self?.recenter() }
        }
        button.addSubview(ticker)

        popover.behavior = .transient
        popover.delegate = self
        let host = NSHostingController(
            rootView: Panel(
                store: store, banners: banners,
                open: { [weak self] s in
                    self?.popover.performClose(nil)
                    openSession(s.id)
                },
                openArchive: { [weak self] in self?.showArchive() },
                openSettings: { [weak self] in self?.showSettings() }))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host

        store.onChange = { [weak self] in
            self?.updateCounts()
            self?.watchPermission()
        }
        store.onNews = { [weak self] in self?.announce($0) }
        store.onLimits = { [weak self] in self?.warn($0) }
        banners.onLimitClick = { [weak self] in self?.showPanel() }
        Hotkey.shared.onPress = { [weak self] in self?.openNext() }
        Hotkey.shared.register()
        store.start()
        ticker.layoutWidth()
        let blink = Timer(timeInterval: 6, repeats: true) { [weak self] _ in self?.ticker.glance() }
        blink.tolerance = 1
        RunLoop.main.add(blink, forMode: .common)
        if CommandLine.arguments.contains("--check") { check() } else { banners.start() }
    }

    private func recenter() {
        guard popover.isShown, let button = item.button else { return }
        // The same rectangle again would not move it.
        popover.positioningRect = button.bounds.insetBy(dx: 1, dy: 0)
        popover.positioningRect = button.bounds
    }

    private func updateCounts() {
        let waiting = store.kind(.waiting), finished = store.kind(.finished)
        ticker.setCounts(waiting: waiting.count, finished: finished.count, working: store.kind(.working).count)
        item.button?.setAccessibilityLabel("Claude: \(waiting.count) waiting for you, \(finished.count) finished")
        banners.keep(Set((waiting + finished).filter { !$0.isRead }.map(\.id)))
    }

    /// macOS doesn't say when you allow or block notifications, so keep looking
    /// while it matters.
    private func watchPermission() {
        if CommandLine.arguments.contains("--check") { return }
        looks += 1
        // Once a minute even when allowed, to notice when you block them.
        if settings?.isVisible == true || (Prefs.banners && banners.isAllowed != true) || looks % 30 == 0 { banners.refresh() }
    }

    /// Once for each limit until it resets. While you are in Claude it waits, if you want quiet there.
    private func warn(_ limits: [Limit]) {
        guard Prefs.banners, Prefs.warnAt > 0, banners.isAllowed == true, !(Prefs.quietInClaude && store.isClaudeInFront) else { return }
        Limit.toWarnAbout(limits, at: Prefs.warnAt).forEach(banners.post)
    }

    func openNext() {
        guard let s = store.next(first: ticker.news?.session) else { return showPanel() }
        popover.performClose(nil)
        openSession(s.id)
    }

    func showArchive() {
        popover.performClose(nil)
        archive.show(store)
    }

    private func announce(_ list: [Session]) {
        let inClaude = store.isClaudeInFront
        if let s = list.first(where: { $0.kind == .waiting }) ?? list.first,
            Prefs.nameSeconds > 0, Prefs.namesInClaude || !inClaude, !popover.isShown
        {
            log.notice("showed \(s.id, privacy: .public) of \(list.count)")
            ticker.show(.init(
                session: s.id, title: s.title, color: s.kind == .waiting ? .systemOrange : .systemBlue, more: list.count - 1))
        }
        let worth = list.filter { $0.kind == .waiting || !Prefs.onlyWaiting }
        if Prefs.banners, !worth.isEmpty, !(Prefs.quietInClaude && inClaude) {
            banners.post(worth)
            log.notice("banners for \(worth.count), allowed: \(self.banners.isAllowed == true)")
        }
    }

    @objc func showSettings() {
        popover.performClose(nil)
        banners.refresh()
        if settings == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(banners: banners)))
            w.title = "Settings"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            settings = w
        }
        NSApp.activate(ignoringOtherApps: true)
        settings?.makeKeyAndOrderFront(nil)
    }

    private func showMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate), keyEquivalent: "")
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    @objc func click() {
        if NSApp.currentEvent?.type == .rightMouseUp { return showMenu() }
        if popover.isShown { return popover.performClose(nil) }
        showPanel()
    }

    func showPanel() {
        guard !popover.isShown else { return }
        banners.refresh()
        store.isOpen = true
        store.maxHeight = (item.button?.window?.screen ?? NSScreen.main)?.visibleFrame.height ?? 800
        popover.show(relativeTo: item.button!.bounds, of: item.button!, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) { store.isOpen = false }
}

if CommandLine.arguments.contains("--dump") {
    dump()
} else if CommandLine.arguments.contains("--login") {
    // Off and on again points macOS to this copy of the app.
    LoginItem.shared.isOn = false
    if CommandLine.arguments.last == "on" { LoginItem.shared.isOn = true }
    print("opens at login:", LoginItem.shared.isOn)
} else if let i = CommandLine.arguments.firstIndex(where: { $0.hasPrefix("--demo") }) {
    Prefs.register()
    NSApplication.shared.setActivationPolicy(.accessory)
    DispatchQueue.main.async {
        if CommandLine.arguments[i] == "--demo" { Demo.savePictures(to: CommandLine.arguments[i + 1]) } else { Demo.writeVideo() }
        exit(0)
    }
    NSApp.run()
} else if let i = CommandLine.arguments.firstIndex(of: "--icon") {
    try? Logo.appIcon().representation(using: .png, properties: [:])?
        .write(to: URL(fileURLWithPath: CommandLine.arguments[i + 1]))
} else {
    let app = NSApplication.shared
    let delegate = App()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
