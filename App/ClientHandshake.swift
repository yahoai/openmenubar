import CryptoKit
import Foundation
import Network
import Security

/// ready 전 단계 (PROTOCOL.md 6): hello로 앱을 확인하고, 처음 보는 앱이면 사용자에게 묻고 토큰을 주고,
/// 아는 앱이면 HMAC으로 서로 토큰을 아는지 확인한다. 이 단계에서는 hello와 auth만 받고 나머지는 끊는다.
final class ClientHandshake {
    static let nonceLength = 16
    static let tokenLength = 32

    private weak var owner: ClientConnection?
    private let endpoint: NWEndpoint
    private let serverPort: UInt16
    private var peer: PeerIdentity?
    /// welcome에 proof를 보낸 뒤 앱의 auth를 기다리는 중
    private var expectedAuth: (key: SymmetricKey, message: Data)?

    init(owner: ClientConnection, endpoint: NWEndpoint, serverPort: UInt16) {
        self.owner = owner
        self.endpoint = endpoint
        self.serverPort = serverPort
    }

    func handle(_ type: String, _ json: [String: Any]) {
        switch type {
        case "hello" where peer == nil: hello(json)
        case "auth" where expectedAuth != nil: auth(json)
        default: owner?.close()
        }
    }

    private func hello(_ json: [String: Any]) {
        guard let owner else { return }
        guard let version = json["v"] as? Int, HostProtocol.versions.contains(version) else {
            owner.send(["type": "welcome", "status": "unsupported", "versions": HostProtocol.versions,
                        "host": HostProtocol.info]) { owner.close() }
            return
        }
        guard let clientNonce = Self.decode(json["nonce"], length: Self.nonceLength) else {
            owner.close()
            return
        }
        guard case let .hostPort(_, port) = endpoint,
              let peer = PeerIdentity.find(clientPort: port.rawValue, serverPort: serverPort) else {
            NSLog("OpenMenuBar: 상대 프로세스를 확인하지 못함 \(endpoint)")
            welcome(status: "denied") { owner.close() }
            return
        }
        NSLog("OpenMenuBar: 연결 \(peer.name) key=\(peer.key) pid=\(peer.pid)")
        self.peer = peer
        let registry = AppRegistry.shared
        guard let entry = registry.entries[peer.key] else {
            welcome(status: "pending")
            owner.showPending(peer)
            AllowPrompt.ask(peer) { [weak self] allowed in
                allowed ? self?.register() : self?.owner?.close()
            }
            return
        }
        registry.remember(peer, allowed: entry.isAllowed)
        if !entry.isAllowed {
            welcome(status: "denied") { owner.close() }
        } else if let token = registry.token(for: peer.key) {
            challenge(token: token, clientNonce: clientNonce)
        } else {
            // 허용은 했지만 토큰을 아직 못 준 앱 (답할 때 이미 끊겼거나 설정에서 허용함): 묻지 않고 바로 등록
            welcome(status: "pending")
            register()
        }
    }

    /// 6.1: 토큰은 보낼 수 있을 때만 만든다. 줄 위로 나가는 건 이때 한 번뿐이다.
    private func register() {
        guard let owner, let peer else { return }
        guard let token = Self.randomBytes(Self.tokenLength),
              AppRegistry.shared.storeToken(token, for: peer.key) else {
            owner.close()
            return
        }
        owner.send(["type": "registered", "token": token.base64EncodedString()])
        owner.becomeReady(peer)
    }

    /// 6.2: proof = HMAC(token, "host" + 앱 nonce + 호스트 nonce), 앱은 "app" + 호스트 nonce + 앱 nonce로 답한다.
    private func challenge(token: Data, clientNonce: Data) {
        guard let hostNonce = Self.randomBytes(Self.nonceLength) else {
            owner?.close()
            return
        }
        let key = SymmetricKey(data: token)
        let proof = HMAC<SHA256>.authenticationCode(for: Data("host".utf8) + clientNonce + hostNonce, using: key)
        expectedAuth = (key, Data("app".utf8) + hostNonce + clientNonce)
        welcome(status: "known", extra: [
            "nonce": hostNonce.base64EncodedString(),
            "proof": Data(proof).base64EncodedString(),
        ])
    }

    /// isValidAuthenticationCode는 상수 시간으로 비교한다.
    private func auth(_ json: [String: Any]) {
        guard let owner, let peer, let expected = expectedAuth else { return }
        expectedAuth = nil
        let proof = Data(base64Encoded: json["proof"] as? String ?? "") ?? Data()
        let (key, message) = expected
        guard HMAC<SHA256>.isValidAuthenticationCode(proof, authenticating: message, using: key) else {
            NSLog("OpenMenuBar: auth proof가 맞지 않아 끊음 key=\(peer.key)")
            owner.close()
            return
        }
        owner.becomeReady(peer)
    }

    private func welcome(status: String, extra: [String: Any] = [:], then: (() -> Void)? = nil) {
        var message: [String: Any] = [
            "type": "welcome", "status": status, "host": HostProtocol.info, "features": HostProtocol.features,
        ]
        if let peer {
            message["app"] = ["bundleId": peer.bundleID, "teamId": peer.teamID ?? "", "name": peer.name]
        }
        owner?.send(message.merging(extra) { $1 }, then: then)
    }

    private static func decode(_ value: Any?, length: Int) -> Data? {
        guard let text = value as? String, let data = Data(base64Encoded: text) else { return nil }
        return data.count == length ? data : nil
    }

    private static func randomBytes(_ count: Int) -> Data? {
        var bytes = [UInt8](repeating: 0, count: count)
        guard SecRandomCopyBytes(kSecRandomDefault, count, &bytes) == errSecSuccess else { return nil }
        return Data(bytes)
    }
}
