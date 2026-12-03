import Foundation

/// 연결 하나의 ready 전 단계 (PROTOCOL.md 6). 받은 메시지마다 다음에 할 일을 돌려준다.
/// registered와 ready는 정해진 차례에만 받는다. 예를 들어 proof를 확인하기 전의 ready는 가짜 호스트로 본다.
struct OpenMenuBarHandshake {
    enum Step {
        /// 다음 메시지를 기다린다 (pending이면 사용자가 답할 때까지)
        case wait
        case send([String: Any])
        case ready
        /// 이 연결을 버리고 평소처럼 다시 시도한다
        case retry
        /// 호스트가 토큰을 증명하지 못했다. 사용자가 원할 때까지 다시 등록하지 않는다.
        case untrusted
        /// 호스트가 이 규약 버전을 받지 않는다. 호스트가 바뀔 때(시작 신호)까지 다시 시도하지 않는다.
        case unsupported
    }

    /// 이 SDK가 쓰는 규약 버전 (PROTOCOL.md 12)
    static let protocolVersion = 1

    private enum Stage {
        case welcome, registered, ready, done
    }

    let nonce: Data
    private var stage = Stage.welcome

    init?() {
        guard let nonce = OpenMenuBarToken.randomBytes(OpenMenuBarToken.nonceLength) else { return nil }
        self.nonce = nonce
    }

    var hello: [String: Any] {
        [
            "type": "hello", "v": Self.protocolVersion, "sdk": "swift/\(OpenMenuBarKitVersion.current)",
            "nonce": nonce.base64EncodedString(),
        ]
    }

    mutating func receive(_ type: String, _ json: [String: Any]) -> Step {
        switch (stage, type) {
        case (.welcome, "welcome"):
            return welcome(json)
        case (.registered, "registered"):
            guard let token = Data(base64Encoded: json["token"] as? String ?? ""),
                  token.count == OpenMenuBarToken.tokenLength else { return .retry }
            OpenMenuBarToken.save(token)
            stage = .ready
            return .wait
        case (.ready, "ready"):
            stage = .done
            return .ready
        default:
            return .retry
        }
    }

    private mutating func welcome(_ json: [String: Any]) -> Step {
        switch json["status"] as? String {
        case "known":
            // 토큰이 없으면 답할 수 없다. 호스트 설정에서 이 앱을 지워야 다시 등록된다 (6.2).
            guard let token = OpenMenuBarToken.load() else { return .retry }
            guard let hostNonce = Data(base64Encoded: json["nonce"] as? String ?? ""),
                  hostNonce.count == OpenMenuBarToken.nonceLength,
                  let proof = Data(base64Encoded: json["proof"] as? String ?? ""),
                  OpenMenuBarToken.isValid(proof, token, "host", nonce, hostNonce) else { return .untrusted }
            stage = .ready
            let answer = OpenMenuBarToken.proof(token, "app", hostNonce, nonce)
            return .send(["type": "auth", "proof": answer.base64EncodedString()])
        case "pending":
            // 토큰이 있는데 처음 보는 앱 취급을 받으면 토큰을 잃은 호스트이거나 가짜 호스트다.
            guard OpenMenuBarToken.load() == nil else { return .untrusted }
            stage = .registered
            return .wait
        case "unsupported":
            return .unsupported
        default:
            // denied: 호스트가 끊는다
            return .retry
        }
    }
}
