import Darwin

/// TCP 연결의 상대 PID를 libproc으로 찾는다 (lsof와 같은 방식).
/// TCP에는 Unix 소켓의 LOCAL_PEERPID 같은 기능이 없어서 모든 프로세스의 소켓을 대조한다.
/// ponytail: 연결마다 전체 프로세스를 훑는다. 연결은 앱 시작 때 한 번이라 충분하고, 느리면 같은 uid만 훑도록 좁힌다.
enum SocketOwner {
    static func pid(localPort: UInt16, remotePort: UInt16) -> pid_t? {
        let me = getpid()
        return allPIDs().reversed().first { pid in
            pid != me && hasSocket(pid: pid, localPort: localPort, remotePort: remotePort)
        }
    }

    static func uid(of pid: pid_t) -> uid_t? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return info.pbi_uid
    }

    private static func allPIDs() -> [pid_t] {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(count) + 64)
        let filled = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        return Array(pids.prefix(Int(max(filled, 0))))
    }

    private static func hasSocket(pid: pid_t, localPort: UInt16, remotePort: UInt16) -> Bool {
        let bytes = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard bytes > 0 else { return false }
        let stride = MemoryLayout<proc_fdinfo>.stride
        var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(bytes) / stride)
        let filled = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fds, bytes)
        guard filled > 0 else { return false }

        for fd in fds.prefix(Int(filled) / stride) where fd.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) {
            var info = socket_fdinfo()
            let size = Int32(MemoryLayout<socket_fdinfo>.size)
            guard proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDSOCKETINFO, &info, size) == size,
                  info.psi.soi_kind == Int32(SOCKINFO_TCP) else { continue }
            let ports = info.psi.soi_proto.pri_tcp.tcpsi_ini
            if networkPort(ports.insi_lport) == localPort && networkPort(ports.insi_fport) == remotePort {
                return true
            }
        }
        return false
    }

    /// libproc은 포트를 네트워크 바이트 순서로 준다 (ntohs).
    private static func networkPort(_ raw: Int32) -> UInt16 {
        UInt16(bigEndian: UInt16(truncatingIfNeeded: raw))
    }
}
