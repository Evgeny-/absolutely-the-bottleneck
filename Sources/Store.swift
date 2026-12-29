// Keeps the panel's data current and decides what is worth announcing.

import AppKit

final class Store: ObservableObject {
    @Published var sessions: [Session] = []
    @Published var use = SystemUse()
    @Published var limits: [Limit] = []
    @Published private var pinned = Set<String>()

    var onChange: () -> Void = {}
    var onNews: ([Session]) -> Void = { _ in }
    var onLimits: ([Limit]) -> Void = { _ in }
    /// Of the screen with the icon.
    var maxHeight: CGFloat = 800
    var isOpen = false { didSet { if isOpen { refreshDetails() } } }

    private let queue = DispatchQueue(label: "reader", qos: .utility)
    private let reader = SessionReader()
    private var announced: [String: Double]?
    /// Worked at the last look. Their end is news even if the reply itself is old.
    private var worked = Set<String>()
    private var timers: [Timer] = []
    private var isReading = false

    func start() {
        refresh()
        every(2) { [weak self] in self?.refresh() }
        every(4) { [weak self] in if self?.isOpen == true { self?.refreshDetails() } }
        // Also while it is closed: for the limit warning, and so it opens with numbers.
        every(30) { [weak self] in self?.refreshDetails() }
    }

    /// What to open next: the session just announced, then questions, new replies and
    /// decisions, each with the longest wait first. Every call goes on to another one.
    func next(first: String?) -> Session? {
        let list = [Kind.waiting, .finished, .decision].flatMap { kind($0).sorted { $0.since < $1.since } }.filter { !$0.isOnScreen }
        let new = list.filter { visited[$0.id] != $0.eventKey }
        if new.isEmpty { visited = [:] }
        let s = new.first { $0.id == first } ?? new.first ?? list.first
        if let s { visited[s.id] = s.eventKey }
        return s
    }
    private var visited: [String: Double] = [:]

    func kind(_ k: Kind) -> [Session] { sessions.filter { $0.kind == k } }

    private func every(_ s: Double, _ run: @escaping () -> Void) {
        let t = Timer(timeInterval: s, repeats: true) { _ in run() }
        t.tolerance = s / 5
        RunLoop.main.add(t, forMode: .common)
        timers.append(t)
    }

    private func refresh() {
        let inFront = isClaudeInFront
        queue.async { [self] in
            let list = reader.read(claudeInFront: inFront)
            DispatchQueue.main.async { self.apply(list) }
        }
    }

    private func apply(_ list: [Session]) {
        let isFirst = announced == nil
        let ready = list.filter { ($0.kind == .waiting || $0.kind == .finished) && $0.isSettled }
        if let old = announced {
            let news = ready.filter {
                !$0.isRead && $0.eventKey > old[$0.id] ?? 0 && (worked.contains($0.id) || Date().timeIntervalSince($0.since) < 120)
            }
            if !news.isEmpty { onNews(news) }
        }
        var next = announced ?? [:]
        for s in ready { next[s.id] = max(next[s.id] ?? 0, s.eventKey) }
        announced = next
        worked = Set(list.filter { $0.kind == .working || !$0.isSettled && worked.contains($0.id) }.map(\.id))
        sessions = list
        if isFirst { refreshDetails() }
        onChange()
    }

    func refreshDetails() {
        guard !isReading else { return }
        isReading = true
        let open = sessions
        queue.async { [self] in
            let use = SystemReader.read(open)
            let limits = Limit.read(), pinned = Self.readPinned()
            DispatchQueue.main.async {
                (self.use, self.limits, self.pinned, self.isReading) = (use, limits, pinned, false)
                self.onLimits(limits)
            }
        }
    }

    /// Sessions you could archive: idle ones that you have read and not pinned.
    var archivable: [Session] { sessions.filter { $0.kind == .idle && $0.pid > 0 && !pinned.contains($0.id) } }

    private static func readPinned() -> Set<String> {
        let config = readJSON(supportDir + "/claude_desktop_config.json")
        let prefs = (config?["preferences"] as? [String: Any])?["epitaxyPrefs"] as? [String: Any]
        let list = (prefs?["dframe-local-slice"] as? [String: Any])?["pinnedOrder"] as? [String] ?? []
        return Set(list.map { $0.replacingOccurrences(of: "code:", with: "") })
    }

    func markAsRead(_ list: [Session]) {
        SessionReader.clear(list)
        refresh()
    }

    func stop(_ g: ServerGroup) {
        let alert = NSAlert()
        alert.messageText = "Stop \(g.name)?"
        let ports = g.ports.map { ":\($0)" }.joined(separator: ", ")
        let count = g.procs.count == 1 ? "1 process" : "\(g.procs.count) processes"
        alert.informativeText = "\(count) on \(ports) will be asked to quit.\n\n\((g.folder as NSString).abbreviatingWithTildeInPath)"
        alert.addButton(withTitle: "Stop")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        SystemReader.stop(g)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.refreshDetails() }
    }

    var isClaudeInFront: Bool { NSWorkspace.shared.frontmostApplication?.bundleIdentifier == claudeBundleID }
}
