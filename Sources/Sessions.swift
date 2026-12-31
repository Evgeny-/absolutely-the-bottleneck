// Reads which Claude desktop sessions are working, finished or waiting.
//
// None of these files are documented, so every field is optional and a
// missing one only hides that piece of information.

import AppKit

let claudeBundleID = "com.anthropic.claudefordesktop"
let supportDir = NSHomeDirectory() + "/Library/Application Support/Claude"

/// A decision is a reply you have read that still leaves the next step to you.
/// A project's own sessions answer to the project: Claude doesn't list them or tell you about them.
enum Kind { case waiting, finished, working, decision, idle, project }

struct PullRequest {
    let number: Int
    let isOpen, isMerged: Bool
}

struct Session: Identifiable {
    let id: String
    let pid: Int32
    var folder = ""
    var title: String
    var kind: Kind
    var detail: String
    var since: Date
    /// Changes when there is something new to announce.
    var eventKey: Double
    /// False for a moment after a reply, until Claude has summed it up.
    var isSettled: Bool
    /// You have opened it since. A question stays until you answer it.
    var isRead: Bool
    var isOnScreen = false
    var pulls: [PullRequest] = []

    /// Nothing is left to do here, as far as one can tell from outside.
    var looksDone: Bool {
        let quiet = Date().timeIntervalSince(since)
        return kind == .idle && !pulls.contains { $0.isOpen } && quiet > (pulls.isEmpty ? 86400 : 3600)
    }
}

final class SessionReader {
    private var paths: [String: String] = [:]
    private var cache: [String: (changed: Date, data: [String: Any])] = [:]
    private var logOffset: UInt64 = 0
    private var hasReadLog = false
    private var focused: String?
    /// Replies that arrived while their session was on screen.
    private var seen = UserDefaults.standard.dictionary(forKey: "seen") as? [String: Double] ?? [:]
    /// Sessions with an open question: they still wait when Claude restarts and their process is gone.
    private var asking = Set(UserDefaults.standard.stringArray(forKey: "asking") ?? [])
    /// Pull requests that any open session knows as merged or closed.
    private var settledPulls = Set<String>()

    /// Marks replies as read here. Claude keeps its own marks, and nothing outside can change them.
    static func clear(_ list: [Session]) {
        var cleared = cleared
        for s in list { cleared[s.id] = s.eventKey }
        let monthAgo = (Date().timeIntervalSince1970 - 30 * 86400) * 1000
        UserDefaults.standard.set(cleared.filter { $0.value > monthAgo }, forKey: "cleared")
    }
    private static var cleared: [String: Double] { UserDefaults.standard.dictionary(forKey: "cleared") as? [String: Double] ?? [:] }

    func read(claudeInFront: Bool) -> [Session] {
        readFocus()
        let dir = NSHomeDirectory() + "/.claude/sessions"
        let files = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
        let before = seen
        var open: [(id: String, pid: Int32, live: [String: Any], d: [String: Any])] = []
        for f in files where f.hasSuffix(".json") {
            guard let live = readJSON(dir + "/" + f), let id = live["hostSessionId"] as? String,
                case let pid = Int32(num(live["pid"])), isRunning(pid, live),
                let d = details(id), d["isArchived"] as? Bool != true
            else { continue }
            open.append((id, pid, live, d))
        }
        for id in asking.subtracting(open.map(\.id)) {
            guard let d = details(id), d["isArchived"] as? Bool != true, isAsking(d) else { continue }
            open.append((id, 0, [:], d))
        }
        let ids = Set(open.map(\.id))
        cache = cache.filter { ids.contains($0.key) }
        settledPulls = Set(open.flatMap { pulls($0.d) }.filter { $0["state"] as? String != "OPEN" }.map(pullName))
        let cleared = Self.cleared
        let out = open.map {
            session($0.id, $0.pid, $0.live, $0.d, onScreen: claudeInFront && focused == $0.id, cleared: cleared[$0.id] ?? 0)
        }
        if seen != before { UserDefaults.standard.set(seen, forKey: "seen") }
        let asks = Set(out.filter { $0.kind == .waiting }.map(\.id))
        if asks != asking {
            asking = asks
            UserDefaults.standard.set(Array(asks), forKey: "asking")
        }
        return out.sorted { $0.since > $1.since }
    }

    /// The file can outlive a crash, and macOS gives its process id to another program.
    private func isRunning(_ pid: Int32, _ live: [String: Any]) -> Bool {
        guard pid > 0, let p = Processes.one(pid) else { return false }
        let text = (live["procStart"] as? String ?? "").replacingOccurrences(of: "  ", with: " ")
        guard let start = Self.startFormat.date(from: text) else { return true }
        return abs(start.timeIntervalSince1970 - Double(p.start)) < 3
    }

    private static let startFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "EEE MMM d HH:mm:ss yyyy"
        return f
    }()

    private func pulls(_ d: [String: Any]) -> [[String: Any]] {
        (d["prs"] as? [[String: Any]] ?? []).filter { $0["dismissed"] as? Bool != true }
    }

    private func pullName(_ p: [String: Any]) -> String { "\(p["repo"] as? String ?? "")#\(Int(num(p["prNumber"])))" }

    private func session(
        _ id: String, _ pid: Int32, _ live: [String: Any], _ d: [String: Any], onScreen: Bool, cleared: Double
    ) -> Session {
        let status = live["status"] as? String ?? "idle"
        let changed = num(live["statusUpdatedAt"])
        let ended = num(d["lastTurnEdgeAt"])
        let isCurrent = d["postTurnSummaryFor"] as? String == d["lastAssistantUuid"] as? String
        let summary = isCurrent ? d["postTurnSummary"] as? [String: Any] : nil
        let wrapUp = (d["turnWrapUp"] as? [String: Any])?["description"] as? String
        let detail = summary?["status_detail"] as? String ?? wrapUp ?? ""
        if onScreen { seen[id] = ended }
        var s = Session(
            id: id, pid: pid, folder: live["cwd"] as? String ?? "", title: d["title"] as? String ?? "Untitled", kind: .idle, detail: detail,
            since: Date(timeIntervalSince1970: ended / 1000), eventKey: ended, isSettled: true,
            isRead: ended <= max(num(d["lastFocusedAt"]), seen[id] ?? 0, cleared), isOnScreen: onScreen)
        s.pulls = pulls(d).map {
            PullRequest(
                number: Int(num($0["prNumber"])), isOpen: !settledPulls.contains(pullName($0)),
                isMerged: $0["state"] as? String == "MERGED")
        }

        // Until you take it over from the project.
        if let spawn = d["remoteControlSpawn"] as? [String: Any], spawn["projectThreadChild"] as? Bool == true, spawn["detachedAt"] == nil {
            s.kind = .project
            return s
        }
        switch status {
        case "waiting":
            s.kind = .waiting
            s.detail = "Needs your approval or an answer"
            s.since = Date(timeIntervalSince1970: changed / 1000)
            s.eventKey = changed
            s.isRead = onScreen
        case "idle":
            // The same marks as in Claude's own list: a question it asked you, then
            // work that goes on in the background, then a reply you haven't opened.
            if isAsking(d) {
                s.kind = .waiting
                if let ask = summary?["needs_action"] as? String, !ask.isEmpty { s.detail = ask }
                // Announced even if the reply was, a moment before the question was known.
                s.eventKey = ended + 0.5
            } else if summary?["goes_on"] as? Bool == true, worksInBackground(pid, live, since: s.since) {
                s.kind = .working
            } else if !s.isRead {
                s.kind = .finished
                s.isSettled = summary != nil || Date().timeIntervalSince(s.since) > 8
            } else if ended > cleared, let need = openDecision(summary, d, s) {
                s.kind = .decision
                s.detail = need
            }
        default:
            s.kind = .working
            s.detail = ""
            s.since = Date(timeIntervalSince1970: changed / 1000)
        }
        return s
    }

    /// The file can keep a question that Claude no longer shows: after a week, or
    /// once all pull requests of the session have been merged or closed since.
    private func isAsking(_ d: [String: Any]) -> Bool {
        guard let ask = d["standingAsk"] as? [String: Any] else { return false }
        let asked = num(ask["at"]), own = pulls(d).filter { $0["inherited"] as? Bool != true }
        if Date().timeIntervalSince1970 - asked / 1000 > 7 * 86400 { return false }
        return own.contains { $0["state"] as? String == "OPEN" } || !own.contains { num($0["mergedSeenAt"]) > asked }
    }

    /// What the last reply left to you. It is out of date after a day, or once
    /// the pull request it is about has been merged or closed.
    private func openDecision(_ summary: [String: Any]?, _ d: [String: Any], _ s: Session) -> String? {
        guard Date().timeIntervalSince(s.since) < 86400,
            ["blocked", "need_input"].contains(summary?["status_category"] as? String ?? ""),
            let need = summary?["needs_action"] as? String, !need.isEmpty
        else { return nil }
        let named = s.pulls.filter { need.range(of: "#\($0.number)\\b", options: .regularExpression) != nil }
        if !named.isEmpty { return named.contains(where: \.isOpen) ? need : nil }
        return pulls(d).contains { $0["own"] as? Bool == true && num($0["mergedSeenAt"]) > s.eventKey } ? nil : need
    }

    /// Claude's "goes on" can also mean something outside, such as CI, and then its
    /// list shows a new reply. So look for a command or an agent that really runs.
    private func worksInBackground(_ pid: Int32, _ live: [String: Any], since ended: Date) -> Bool {
        let halfHourAgo = Date() - 30 * 60
        guard pid > 0, ended > halfHourAgo else { return false }
        // Claude's connectors and git helpers are children too, but only commands
        // that a session runs load its saved shell first.
        let start = UInt64(halfHourAgo.timeIntervalSince1970), mark = Data("/shell-snapshots/".utf8)
        if Processes.children(pid).contains(where: { $0.start > start && Processes.commandLine($0.pid).range(of: mark) != nil }) {
            return true
        }
        guard let cwd = live["cwd"] as? String, let id = live["sessionId"] as? String else { return false }
        let project = cwd.replacingOccurrences(of: "[^A-Za-z0-9]", with: "-", options: .regularExpression)
        let dir = URL(fileURLWithPath: NSHomeDirectory() + "/.claude/projects/\(project)/\(id)/subagents")
        // An agent can be quiet for long, but when it ends Claude replies again.
        let files = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])
        for case let f as URL in files ?? .init() where f.pathExtension == "jsonl" {
            if let wrote = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate, wrote > ended { return true }
        }
        return false
    }

    private func details(_ id: String) -> [String: Any]? {
        guard let path = paths[id] ?? find(id) else { return nil }
        paths[id] = path
        let attrs = try? FileManager.default.attributesOfItem(atPath: path)
        guard let changed = attrs?[.modificationDate] as? Date else {
            paths[id] = nil
            return nil
        }
        if let c = cache[id], c.changed == changed { return c.data }
        guard let data = readJSON(path) else { return cache[id]?.data }
        cache[id] = (changed, data)
        return data
    }

    private func find(_ id: String) -> String? {
        let fm = FileManager.default
        let root = supportDir + "/claude-code-sessions"
        for a in (try? fm.contentsOfDirectory(atPath: root)) ?? [] {
            for b in (try? fm.contentsOfDirectory(atPath: root + "/" + a)) ?? [] {
                let p = "\(root)/\(a)/\(b)/\(id).json"
                if fm.fileExists(atPath: p) { return p }
            }
        }
        return nil
    }

    /// Claude only tells its own log which session is on screen.
    private func readFocus() {
        let log = NSHomeDirectory() + "/Library/Logs/Claude/main.log"
        guard let h = FileHandle(forReadingAtPath: log) else { return }
        defer { try? h.close() }
        let size = (try? h.seekToEnd()) ?? 0
        if size < logOffset { logOffset = 0 }
        guard size > logOffset, (try? h.seek(toOffset: logOffset)) != nil, let data = try? h.readToEnd() else { return }
        let isFirst = !hasReadLog
        (logOffset, hasReadLog) = (size, true)
        // A new log may not name the session yet; the one before it does.
        let id = lastFocus(data) ?? (isFirst ? FileManager.default.contents(atPath: log.replacingOccurrences(of: ".log", with: "1.log")).flatMap(lastFocus) : nil)
        if let id { focused = id == "null" ? nil : id }
    }

    private func lastFocus(_ log: Data) -> String? {
        guard let r = log.range(of: Data("setFocusedSession: sessionId=".utf8), options: .backwards) else { return nil }
        return String(decoding: log[r.upperBound...].prefix { $0 != 10 && $0 != 32 }, as: UTF8.self)
    }
}

func openSession(_ id: String) {
    if let url = URL(string: "claude://code/continue?session=\(id)") { NSWorkspace.shared.open(url) }
}
