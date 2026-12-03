import AppKit

/// 접속한 TCP 상대 프로세스의 정체. 앱이 보낸 값이 아니라 커널이 확인한 코드 서명에서 읽는다.
/// 이름과 아이콘은 커널이 알려 준 실행 파일 경로의 번들에서 읽는다. 앱이 스스로 바꿀 수 있는
/// NSRunningApplication의 이름이나 아이콘은 쓰지 않는다.
struct PeerIdentity {
    let pid: pid_t
    let bundleID: String
    let teamID: String?
    let cdhash: String
    /// 실행 파일이 든 .app 번들 경로. 번들이 아니면 실행 파일 경로.
    let path: String
    let name: String

    /// 등록 키: 번들 ID + Team ID. 서명이 없으면(ad-hoc) Team ID 대신 cdhash.
    var key: String {
        "\(bundleID)|\(teamID ?? cdhash)"
    }

    var isUnsigned: Bool {
        teamID == nil
    }

    var icon: NSImage {
        NSWorkspace.shared.icon(forFile: path)
    }

    static func find(clientPort: UInt16, serverPort: UInt16) -> PeerIdentity? {
        guard let pid = SocketOwner.pid(localPort: clientPort, remotePort: serverPort),
              SocketOwner.uid(of: pid) == getuid(),
              let signature = RunningCodeSignature(pid: pid),
              let path = bundlePath(of: pid) else { return nil }
        return PeerIdentity(
            pid: pid,
            bundleID: signature.identifier,
            teamID: signature.teamID,
            cdhash: signature.cdhash,
            path: path,
            name: displayName(path)
        )
    }

    /// 실행 파일에서 가장 가까운 .app 폴더 (도우미 앱이면 도우미 자신의 번들)
    private static func bundlePath(of pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        let executable = URL(fileURLWithPath: String(cString: buffer))
        var url = executable
        while url.path != "/" {
            url.deleteLastPathComponent()
            if url.pathExtension == "app" {
                return url.path
            }
        }
        return executable.path
    }

    private static func displayName(_ path: String) -> String {
        let name = FileManager.default.displayName(atPath: path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }
}
