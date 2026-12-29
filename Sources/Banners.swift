// macOS notifications for sessions that finished or wait for you.

import AppKit
import UserNotifications

final class Banners: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    /// Nil until you have answered macOS's question.
    @Published private(set) var isAllowed: Bool? {
        // Your own Claude hooks can read this, to leave the notifications to this app.
        didSet {
            if CommandLine.arguments.contains("--check") { return }
            UserDefaults.standard.set(isAllowed == true, forKey: "sendsBanners")
        }
    }
    private lazy var center = UNUserNotificationCenter.current()
    private var unread: Set<String>?
    var onLimitClick: () -> Void = {}

    init(isAllowed: Bool? = nil) { self.isAllowed = isAllowed }

    func start() {
        center.delegate = self
        if Prefs.banners { ask() } else { refresh() }
    }

    func ask() {
        center.requestAuthorization(options: [.alert, .sound]) { [weak self] _, _ in self?.refresh() }
    }

    /// macOS asks only once; after a no, only its own settings can turn them on.
    func turnOn() {
        if isAllowed == false { openSystemSettings() } else { ask() }
    }

    func refresh() {
        center.getNotificationSettings { [weak self] s in
            let allowed: Bool? = s.authorizationStatus == .notDetermined ? nil : s.authorizationStatus == .authorized
            DispatchQueue.main.async { if self?.isAllowed != allowed { self?.isAllowed = allowed } }
        }
    }

    func post(_ list: [Session]) {
        // You may have blocked them since, so look again in any case.
        refresh()
        guard isAllowed == true else { return }
        for (i, s) in list.enumerated() {
            let c = UNMutableNotificationContent()
            c.title = s.title
            c.body = s.detail.isEmpty ? (s.kind == .waiting ? "Waiting for you" : "Finished") : s.detail
            if s.kind == .waiting { c.subtitle = "Waiting for you" }
            if i == 0 { c.sound = sound }
            c.userInfo = ["session": s.id]
            // A new name each time: under a known one macOS only updates the old
            // notification, without a banner or a sound.
            let name = "\(s.id) \(s.eventKey)"
            remove { $0 == s.id && $1 != name }
            center.add(UNNotificationRequest(identifier: name, content: c, trigger: nil))
        }
    }

    func post(_ limit: Limit) {
        guard isAllowed == true else { return }
        let c = UNMutableNotificationContent()
        c.title = "\(limit.title): \(Int(limit.used.rounded()))% used"
        c.body = limit.resetText ?? "Some of it is left"
        c.sound = sound
        center.add(UNNotificationRequest(identifier: "limit \(limit.title) \(Date().timeIntervalSince1970)", content: c, trigger: nil))
    }

    /// Takes away the notifications of sessions you have opened since, also
    /// those from before a restart of this app.
    func keep(_ unread: Set<String>) {
        guard unread != self.unread else { return }
        self.unread = unread
        remove { session, _ in !unread.contains(session) }
    }

    func remove(_ isGone: @escaping (_ session: String, _ name: String) -> Bool) {
        center.getDeliveredNotifications { [center] list in
            let gone = list.map(\.request).filter { r in Self.session(r).map { isGone($0, r.identifier) } ?? false }.map(\.identifier)
            if !gone.isEmpty { center.removeDeliveredNotifications(withIdentifiers: gone) }
        }
    }

    /// Nil for a warning about a limit.
    private static func session(_ r: UNNotificationRequest) -> String? {
        r.content.userInfo["session"] as? String ?? (r.identifier.hasPrefix("local_") ? r.identifier : nil)
    }

    private var sound: UNNotificationSound? {
        switch Prefs.sound {
        case "None": return nil
        case "Default": return .default
        default: return UNNotificationSound(named: .init(Prefs.sound + ".aiff"))
        }
    }

    func openSystemSettings() {
        let id = Bundle.main.bundleIdentifier ?? ""
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)")!)
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler done: @escaping () -> Void
    ) {
        if let id = Self.session(response.notification.request) { openSession(id) } else { onLimitClick() }
        done()
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        done([.banner, .list, .sound])
    }
}
