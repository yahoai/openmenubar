import Foundation

/// 규약(PROTOCOL.md)에서 모든 구현이 함께 쓰는 고정값과 이 호스트의 정보.
enum HostProtocol {
    static let candidatePorts: [UInt16] = [47621, 47622, 47623, 47624, 47625]
    static let readyNotification = Notification.Name("openmenubar.host.ready")
    static let urlScheme = "openmenubar-host"
    /// 지원하는 규약 버전. 0(인증 없음)은 받지 않고 unsupported로 답한다 (PROTOCOL.md 12).
    static let versions = [1]
    /// probe에 이 시간 안에 답이 없으면 규약을 모르는 프로그램으로 본다.
    static let probeTimeout: TimeInterval = 0.5

    static var name: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "OpenMenuBar"
    }

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// welcome에 알리는 아이템 기능 (PROTOCOL.md 6.3, ITEMS.md 1). 구현한 것만 넣는다.
    static let features = ["color-icon", "mono-digits", "menu-icon", "custom"]

    /// welcome에 넣는 호스트 정보
    static var info: [String: Any] {
        ["name": name, "version": version]
    }

    /// probe에 대한 답 (PROTOCOL.md 4.3)
    static var hostMessage: [String: Any] {
        ["type": "host", "name": name, "version": version, "versions": versions]
    }
}
