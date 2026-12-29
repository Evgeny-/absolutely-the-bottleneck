// Reads processes, memory, folders and listening ports straight from macOS.

import Darwin
import Foundation

struct Proc {
    let pid: Int32
    let ppid: Int32
    let start: UInt64
}

enum Processes {
    static func all() -> [Int32: Proc] {
        var pids = [Int32](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let n = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<Int32>.size))
        var out: [Int32: Proc] = [:]
        for pid in pids.prefix(Int(max(n, 0))) where pid > 0 {
            if let p = one(pid) { out[pid] = p }
        }
        return out
    }

    /// Only the current user's processes; macOS hides the rest.
    static func one(_ pid: Int32) -> Proc? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size,
            info.pbi_uid == getuid()
        else { return nil }
        return Proc(pid: pid, ppid: Int32(info.pbi_ppid), start: info.pbi_start_tvsec)
    }

    static func children(_ pid: Int32) -> [Proc] {
        var pids = [Int32](repeating: 0, count: 256)
        let n = proc_listchildpids(pid, &pids, Int32(pids.count * MemoryLayout<Int32>.size))
        return pids.prefix(Int(max(n, 0))).compactMap(one)
    }

    /// The same number as Activity Monitor's Memory column.
    static func memory(_ pid: Int32) -> UInt64 {
        var info = rusage_info_v4()
        let ok = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
            }
        }
        return ok == 0 ? info.ri_phys_footprint : 0
    }

    static func name(_ pid: Int32) -> String {
        var buf = [CChar](repeating: 0, count: 4096)
        guard proc_pidpath(pid, &buf, UInt32(buf.count)) > 0 else { return "" }
        return (String(cString: buf) as NSString).lastPathComponent
    }

    /// The program, its arguments and its environment, as macOS keeps them.
    static func commandLine(_ pid: Int32) -> Data {
        var mib = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 0 else { return Data() }
        var buf = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buf, &size, nil, 0) == 0 else { return Data() }
        return Data(buf.prefix(size))
    }

    static func folder(_ pid: Int32) -> String {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return "" }
        return withUnsafePointer(to: &info.pvi_cdir.vip_path) {
            $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) { String(cString: $0) }
        }
    }

    static func listeningPorts(_ pid: Int32) -> [Int] {
        let size = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard size > 0 else { return [] }
        let stride = MemoryLayout<proc_fdinfo>.stride
        var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(size) / stride)
        let used = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fds, size)
        var ports = Set<Int>()
        for fd in fds.prefix(Int(max(used, 0)) / stride) where fd.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) {
            var s = socket_fdinfo()
            let want = Int32(MemoryLayout<socket_fdinfo>.size)
            guard proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDSOCKETINFO, &s, want) == want,
                s.psi.soi_kind == Int32(SOCKINFO_TCP),
                s.psi.soi_proto.pri_tcp.tcpsi_state == Int32(TSI_S_LISTEN)
            else { continue }
            let raw = s.psi.soi_proto.pri_tcp.tcpsi_ini.insi_lport
            ports.insert(Int(UInt16(bigEndian: UInt16(truncatingIfNeeded: raw))))
        }
        return ports.sorted()
    }
}
