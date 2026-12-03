import CryptoKit
import Foundation
import Security

/// 호스트가 등록 때 준 토큰과 HMAC 계산 (PROTOCOL.md 6). 토큰은 이 앱의 키체인에 등록 키별로 둔다.
/// 등록 키는 호스트와 같은 방식(번들 ID + Team ID, 서명이 없으면 cdhash)이라서,
/// 서명 없는 앱이 새로 빌드되면 키가 바뀌고 옛 빌드의 토큰은 없는 것으로 본다 (6.2).
enum OpenMenuBarToken {
    static let nonceLength = 16
    static let tokenLength = 32
    private static let keychainService = "OpenMenuBar host token"

    /// 자기 서명에서 읽는다. 서명을 못 읽으면 토큰을 저장하지도 찾지도 않는다.
    private static let ownKey: String? = {
        var code: SecCode?
        var staticCode: SecStaticCode?
        var info: CFDictionary?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode,
              SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info)
                == errSecSuccess,
              let dict = info as? [String: Any],
              let identifier = dict[kSecCodeInfoIdentifier as String] as? String else { return nil }
        let cdhash = (dict[kSecCodeInfoUnique as String] as? Data)?.map { String(format: "%02x", $0) }.joined()
        guard let owner = dict[kSecCodeInfoTeamIdentifier as String] as? String ?? cdhash else { return nil }
        return "\(identifier)|\(owner)"
    }()

    static func load() -> Data? {
        guard var query = keychainQuery() else { return nil }
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let token = result as? Data, token.count == tokenLength else { return nil }
        return token
    }

    static func save(_ token: Data) {
        guard let query = keychainQuery() else { return }
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData as String] = token
        SecItemAdd(item as CFDictionary, nil)
    }

    static func delete() {
        guard let query = keychainQuery() else { return }
        SecItemDelete(query as CFDictionary)
    }

    static func randomBytes(_ count: Int) -> Data? {
        var bytes = [UInt8](repeating: 0, count: count)
        guard SecRandomCopyBytes(kSecRandomDefault, count, &bytes) == errSecSuccess else { return nil }
        return Data(bytes)
    }

    /// HMAC-SHA256(token, label + first + second). 논스는 base64가 아니라 원래 바이트를 잇는다.
    static func proof(_ token: Data, _ label: String, _ first: Data, _ second: Data) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: Data(label.utf8) + first + second, using: SymmetricKey(data: token)))
    }

    /// 상수 시간 비교
    static func isValid(_ proof: Data, _ token: Data, _ label: String, _ first: Data, _ second: Data) -> Bool {
        HMAC<SHA256>.isValidAuthenticationCode(
            proof, authenticating: Data(label.utf8) + first + second, using: SymmetricKey(data: token)
        )
    }

    private static func keychainQuery() -> [String: Any]? {
        guard let ownKey else { return nil }
        return [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: ownKey,
        ]
    }
}
