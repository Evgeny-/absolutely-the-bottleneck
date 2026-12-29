// Sorts Claude's memory into sessions, the app and local servers.

import AppKit

struct ServerGroup: Identifiable {
    var id: String { folder }
    let folder: String
    var name = ""
    var ports: [Int] = []
    var memory: UInt64 = 0
    /// Start times guard against stopping a reused process id.
    var procs: [Proc] = []
}

struct SystemUse {
    var app: UInt64 = 0
    var sessions: UInt64 = 0
    var sessionCount = 0
    var memoryOf: [Int32: UInt64] = [:]
    var servers: [ServerGroup] = []
    var serverMemory: UInt64 { servers.reduce(0) { $0 + $1.memory } }
    var total: UInt64 { app + sessions + serverMemory }
}

enum SystemReader {
    static func read(_ sessions: [Session]) -> SystemUse {
        let sessionPids = Set(sessions.map(\.pid).filter { $0 > 0 })
        let folders = Set(sessions.map(\.folder)).subtracting(["", "/", NSHomeDirectory()])
        var roots: [String: String?] = [:]
        func root(_ pid: Int32) -> String? {
            let folder = Processes.folder(pid)
            if let known = roots[folder] { return known }
            let found = Self.root(folder, near: folders)
            roots[folder] = .some(found)
            return found
        }

        let procs = Processes.all()
        var kids: [Int32: [Int32]] = [:]
        for p in procs.values { kids[p.ppid, default: []].append(p.pid) }
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: claudeBundleID)
            .map(\.processIdentifier)

        var use = SystemUse()
        use.sessionCount = sessionPids.count
        var groups: [String: ServerGroup] = [:]
        var seen = Set<Int32>()

        func groupIfServer(_ pid: Int32) -> String? {
            guard let root = root(pid), !sessionPids.contains(pid),
                !["claude", "limactl", "ssh"].contains(Processes.name(pid))
            else { return nil }
            let ports = Processes.listeningPorts(pid)
            guard !ports.isEmpty else { return nil }
            groups[root, default: ServerGroup(folder: root)].ports += ports
            return root
        }

        // Every process belongs to the nearest server or session above it.
        func walk(_ pid: Int32, _ session: Int32?, _ server: String?) {
            guard seen.insert(pid).inserted, let p = procs[pid] else { return }
            let session = sessionPids.contains(pid) ? pid : session
            let server = groupIfServer(pid) ?? server
            let bytes = Processes.memory(pid)
            if let server {
                groups[server]?.memory += bytes
                groups[server]?.procs.append(p)
            } else if let session {
                use.sessions += bytes
                use.memoryOf[session, default: 0] += bytes
            } else {
                use.app += bytes
            }
            for k in kids[pid] ?? [] { walk(k, session, server) }
        }
        for a in apps { walk(a, nil, nil) }

        // Servers that outlived the session which started them.
        for p in procs.values where !seen.contains(p.pid) && p.pid != getpid() {
            guard root(p.pid) != nil, !Processes.listeningPorts(p.pid).isEmpty,
                !["claude", "limactl", "ssh"].contains(Processes.name(p.pid))
            else { continue }
            walk(p.pid, nil, nil)
        }

        use.servers = groups.values
            .map { g in
                var g = g
                g.ports = Array(Set(g.ports)).sorted()
                // The same name in two places needs the folders above it too.
                func end(_ folder: String, _ n: Int) -> String { folder.split(separator: "/").suffix(n).joined(separator: "/") }
                var n = 1
                while n < 9, groups.values.contains(where: { $0.folder != g.folder && end($0.folder, n) == end(g.folder, n) }) { n += 1 }
                g.name = end(g.folder, n)
                return g
            }
            .sorted { $0.memory > $1.memory }
        return use
    }

    /// The repository or worktree in your home folder that a folder is in. Outside of those:
    /// the scratch folder of a session, or the folder right below the one where a session runs.
    static func root(_ folder: String, near sessionFolders: Set<String>) -> String? {
        var dir = folder
        while dir.hasPrefix(NSHomeDirectory() + "/") {
            if FileManager.default.fileExists(atPath: dir + "/.git") { return dir }
            dir = (dir as NSString).deletingLastPathComponent
        }
        let parts = folder.split(separator: "/")
        if let i = parts.firstIndex(of: "scratchpad"), folder.contains("/claude-") {
            return "/" + parts.prefix(i + 2).joined(separator: "/")
        }
        guard let base = sessionFolders.filter({ folder.hasPrefix($0 + "/") }).max(by: { $0.count < $1.count }) else { return nil }
        return "/" + parts.prefix(base.split(separator: "/").count + 1).joined(separator: "/")
    }

    /// Asks the processes to quit; never forces them.
    static func stop(_ group: ServerGroup) {
        for p in group.procs where Processes.one(p.pid)?.start == p.start { kill(p.pid, SIGTERM) }
    }
}
