// How much of the plan's limits is used.
//
// Sessions save it through the mod in `mod/`. Without the mod there is only
// what the Claude app itself saves, which it does rarely.

import Foundation

struct Limit: Identifiable {
    var id: String { title }
    let title: String
    let used: Double
    var resets: Date?

    var resetText: String? {
        guard let resets else { return nil }
        let time = resets.formatted(date: .omitted, time: .shortened)
        return Calendar.current.isDateInToday(resets) ? "Resets at \(time)" : "Resets \(resets.formatted(.dateTime.weekday(.wide))) at \(time)"
    }

    /// Each limit once until it resets, and again if you raise the percentage.
    static func toWarnAbout(_ limits: [Limit], at percent: Double) -> [Limit] {
        var warned = UserDefaults.standard.dictionary(forKey: "warned") as? [String: [Double]] ?? [:]
        let due = limits.filter { l in
            let resets = l.resets?.timeIntervalSince1970 ?? 0
            guard l.used >= percent else { return false }
            if let last = warned[l.title], abs(last[0] - resets) < 600, last[1] >= percent { return false }
            warned[l.title] = [resets, percent]
            return true
        }
        if !due.isEmpty { UserDefaults.standard.set(warned, forKey: "warned") }
        return due
    }

    static func read() -> [Limit] {
        let saved = fromSessions()
        return saved.isEmpty ? fromApp() : saved
    }

    private static func fromSessions() -> [Limit] {
        guard let d = readJSON(NSHomeDirectory() + "/.claude/menu-bar-limits.json"), age(d["savedAt"]) < 86400 else { return [] }
        let names = ["five_hour": "5-hour limit", "seven_day": "Weekly limit", "spend_limit": "Spend limit"]
        return (d["limits"] as? [[String: Any]] ?? []).compactMap { l in
            guard let title = names[l["kind"] as? String ?? ""] else { return nil }
            let resets = (l["resetsAt"] as? String).flatMap(date)
            // Past its reset, the saved number says nothing about the new window.
            if let resets, resets < Date() { return nil }
            return Limit(title: title, used: num(l["percentUsed"]), resets: resets)
        }
    }

    private static func fromApp() -> [Limit] {
        guard let d = readJSON(supportDir + "/plan-usage-history.json"), let samples = d["samples"] as? [[String: Any]],
            let last = samples.max(by: { num($0["t"]) < num($1["t"]) }), let u = last["u"] as? [String: Any]
        else { return [] }
        var out: [Limit] = []
        if let v = u["fh"] as? Double, age(last["t"]) < 3600 { out.append(Limit(title: "5-hour limit", used: v)) }
        if let v = u["sd"] as? Double, age(last["t"]) < 86400 { out.append(Limit(title: "Weekly limit", used: v)) }
        return out
    }

    private static func age(_ ms: Any?) -> Double { Date().timeIntervalSince1970 - num(ms) / 1000 }

    private static func date(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        if let d = f.date(from: s) { return d }
        f.formatOptions.insert(.withFractionalSeconds)
        return f.date(from: s)
    }
}

func readJSON(_ path: String) -> [String: Any]? {
    guard let data = FileManager.default.contents(atPath: path) else { return nil }
    return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
}

func num(_ v: Any?) -> Double { (v as? NSNumber)?.doubleValue ?? 0 }
