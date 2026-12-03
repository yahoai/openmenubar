import Foundation

/// 처음 보는 앱을 줄에 올릴지 사용자의 답을 기다린다 (PROTOCOL.md 6.1). 답은 AppRegistry에 남긴다.
/// 묻는 화면은 줄의 대기 자리에서 나오는 말풍선(AllowPopover)이다. 같은 앱이 답을 기다리는 동안
/// 다시 연결해도 답은 한 번만 받고, 기다리는 연결 모두에게 알린다.
enum AllowPrompt {
    private static var waiters: [String: [(Bool) -> Void]] = [:]

    static func ask(_ peer: PeerIdentity, completion: @escaping (Bool) -> Void) {
        waiters[peer.key, default: []].append(completion)
    }

    static func answer(_ peer: PeerIdentity, allowed: Bool) {
        AppRegistry.shared.remember(peer, allowed: allowed)
        let callbacks = waiters.removeValue(forKey: peer.key) ?? []
        callbacks.forEach { $0(allowed) }
    }
}
