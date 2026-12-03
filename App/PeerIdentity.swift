import AppKit
import Security

/// 접속한 TCP 상대 프로세스의 정체. 앱이 보낸 값이 아니라 코드 서명에서 읽는다.
struct PeerIdentity {
    let pid: pid_t
    let bundleID: String
    let teamID: String?
    let cdhash: String
    let name: String

    /// 등록 키: 번들 ID + Team ID. 서명이 없으면 Team ID 대신 cdhash.
    var key: String {
        "\(bundleID)|\(teamID ?? cdhash)"
    }

    static func find(clientPort: UInt16, serverPort: UInt16) -> PeerIdentity? {
        guard let pid = SocketOwner.pid(localPort: clientPort, remotePort: serverPort),
              SocketOwner.uid(of: pid) == getuid() else { return nil }
        return signature(of: pid)
    }

    private static func signature(of pid: pid_t) -> PeerIdentity? {
        var code: SecCode?
        let attributes = [kSecGuestAttributePid as String: NSNumber(value: pid)] as CFDictionary
        guard SecCodeCopyGuestWithAttributes(nil, attributes, [], &code) == errSecSuccess,
              let code,
              SecCodeCheckValidity(code, [], nil) == errSecSuccess else { return nil }

        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return nil }

        var info: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
        guard SecCodeCopySigningInformation(staticCode, flags, &info) == errSecSuccess,
              let dict = info as? [String: Any],
              let bundleID = dict[kSecCodeInfoIdentifier as String] as? String else { return nil }

        let cdhash = (dict[kSecCodeInfoUnique as String] as? Data)?
            .map { String(format: "%02x", $0) }
            .joined() ?? ""
        return PeerIdentity(
            pid: pid,
            bundleID: bundleID,
            teamID: dict[kSecCodeInfoTeamIdentifier as String] as? String,
            cdhash: cdhash,
            name: NSRunningApplication(processIdentifier: pid)?.localizedName ?? bundleID
        )
    }
}
