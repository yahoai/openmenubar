import AppKit

/// openmenubar-host URL 스킴을 등록한 다른 호스트 앱을 찾는다 (PROTOCOL.md 4.4).
/// 같은 번들 ID의 다른 복사본(예: 디버그 빌드)은 같은 앱으로 보고 뺀다.
enum InstalledHosts {
    private static let warnedKey = "warnedOtherHosts"

    static func otherNames() -> [String] {
        guard let url = URL(string: "\(HostProtocol.urlScheme):") else { return [] }
        let myID = Bundle.main.bundleIdentifier
        let names = NSWorkspace.shared.urlsForApplications(toOpen: url)
            .filter { Bundle(url: $0)?.bundleIdentifier != myID }
            .map { FileManager.default.displayName(atPath: $0.path) }
        return Array(Set(names)).sorted()
    }

    /// 새로 발견한 호스트가 있을 때만 한 번 알린다. 같은 목록으로 매번 묻지 않는다.
    static func warnIfNew() {
        let names = otherNames()
        let warned = UserDefaults.standard.stringArray(forKey: warnedKey) ?? []
        guard !names.isEmpty, names != warned else { return }
        UserDefaults.standard.set(names, forKey: warnedKey)
        HostAlerts.otherHostsInstalled(names)
    }
}
