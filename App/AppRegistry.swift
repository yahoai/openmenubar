import Foundation
import Security

/// 사용자가 허용하거나 거절한 앱 목록(UserDefaults)과 앱별 토큰(호스트 키체인). 메인 스레드에서만 쓴다.
/// 거절로 바꿔도 토큰은 남겨 두어, 다시 허용하면 앱이 갖고 있는 토큰으로 바로 붙는다.
/// 지우면 토큰도 지운다. 그 앱은 토큰을 가진 채 pending을 받으므로, 앱 쪽에서 다시 등록해야 한다 (PROTOCOL.md 6.2).
final class AppRegistry: ObservableObject {
    static let shared = AppRegistry()

    struct Entry: Codable {
        var name: String
        var bundleID: String
        var teamID: String?
        var path: String
        var isAllowed: Bool
    }

    private static let defaultsKey = "registeredApps"
    private static let keychainService = "OpenMenuBar app token"

    @Published private(set) var entries: [String: Entry] = [:]
    /// 허용을 거두거나 지운 키. 연결된 앱을 끊는 데 쓴다.
    var onRevoke: ((String) -> Void)?

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.defaultsKey),
           let saved = try? JSONDecoder().decode([String: Entry].self, from: data) {
            entries = saved
        }
    }

    /// 허용 창의 답을 적거나, 이미 아는 앱의 이름과 경로를 새로 고친다.
    func remember(_ peer: PeerIdentity, allowed: Bool) {
        entries[peer.key] = Entry(
            name: peer.name, bundleID: peer.bundleID, teamID: peer.teamID, path: peer.path, isAllowed: allowed
        )
        save()
    }

    func setAllowed(_ allowed: Bool, for key: String) {
        guard entries[key] != nil else { return }
        entries[key]?.isAllowed = allowed
        save()
        if !allowed {
            onRevoke?(key)
        }
    }

    func remove(_ key: String) {
        entries[key] = nil
        save()
        SecItemDelete(Self.keychainQuery(key) as CFDictionary)
        onRevoke?(key)
    }

    func token(for key: String) -> Data? {
        var query = Self.keychainQuery(key)
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    @discardableResult
    func storeToken(_ token: Data, for key: String) -> Bool {
        let query = Self.keychainQuery(key)
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData as String] = token
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        UserDefaults.standard.set(data, forKey: Self.defaultsKey)
    }

    private static func keychainQuery(_ key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: key,
        ]
    }
}
