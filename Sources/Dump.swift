// `--dump` prints what the panel would show, for checking the numbers.

import Foundation

func dump() {
    let sessions = SessionReader().read(claudeInFront: false)
    for s in sessions where s.kind != .idle { print(s.kind, "|", s.title, "|", ago(s.since), "|", s.detail) }
    print("open sessions", sessions.count, "look done", sessions.filter(\.looksDone).count)
    let t = Date()
    let use = SystemReader.read(sessions)
    print("memory", size(use.total), "app", size(use.app), "sessions", size(use.sessions), "servers", size(use.serverMemory))
    for g in use.servers { print("  ", g.name, g.folder, g.ports, size(g.memory), g.procs.count, "processes") }
    print("system read took", String(format: "%.2f s", Date().timeIntervalSince(t)))
    print("limits", Limit.read().map { "\($0.title): \(Int($0.used))% used" })
}

func size(_ b: UInt64) -> String {
    let mb = Double(b) / 1_048_576
    return mb < 1000 ? "\(Int(mb.rounded())) MB" : String(format: "%.1f GB", mb / 1024)
}

func ago(_ d: Date) -> String {
    let m = Int(max(0, Date().timeIntervalSince(d)) / 60)
    if m < 1 { return "now" }
    if m < 60 { return "\(m)m" }
    return m < 1440 ? "\(m / 60)h" : "\(m / 1440)d"
}
