import Foundation
import Network

/// 앱 하나와의 연결. NDJSON을 줄 단위로 읽어 TrayStore에 반영한다.
/// ready 전(앱 확인, 허용, 토큰, HMAC)은 ClientHandshake가 맡고, 끝나면 becomeReady를 부른다.
final class ClientConnection {
    static let maxLineBytes = 64 * 1024

    let id = UUID()
    private(set) var appKey: String?
    var onIdentified: ((ClientConnection) -> Void)?
    var onClose: ((UUID) -> Void)?

    private let connection: NWConnection
    private let store: TrayStore
    private let serverPort: UInt16
    private var buffer = Data()
    private var isReady = false
    private var isFinished = false
    private lazy var items = ItemMessages(store: store, slotID: id) { [weak self] code, message in
        self?.send(["type": "error", "code": code, "message": message])
    }
    private lazy var handshake = ClientHandshake(owner: self, endpoint: connection.endpoint, serverPort: serverPort)

    init(connection: NWConnection, store: TrayStore, serverPort: UInt16) {
        self.connection = connection
        self.store = store
        self.serverPort = serverPort
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled: self?.finish()
            default: break
            }
        }
        connection.start(queue: .main)
        receive()
    }

    func close() {
        connection.cancel()
    }

    /// then: 전송이 끝난 뒤 할 일 (보내고 바로 끊으면 내용이 잘린다)
    func send(_ json: [String: Any], then: (() -> Void)? = nil) {
        guard var data = try? JSONSerialization.data(withJSONObject: json) else { return }
        data.append(0x0A)
        connection.send(content: data, completion: .contentProcessed { _ in then?() })
    }

    private func finish() {
        guard !isFinished else { return }
        isFinished = true
        // 준비된 자리와 허용을 기다리던 자리 모두 뺀다 (없으면 아무 일도 없다)
        store.removeSlot(id)
        onClose?(id)
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16 * 1024) { [weak self] data, _, done, error in
            guard let self, !self.isFinished else { return }
            if let data {
                self.buffer.append(data)
                self.drainLines()
            }
            if done || error != nil {
                self.close()
            } else {
                self.receive()
            }
        }
    }

    private func drainLines() {
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = buffer.subdata(in: buffer.startIndex..<newline)
            buffer.removeSubrange(buffer.startIndex...newline)
            handle(line)
        }
        if buffer.count > Self.maxLineBytes {
            close()
        }
    }

    private func handle(_ line: Data) {
        guard let json = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
              let type = json["type"] as? String else {
            close()
            return
        }
        guard isReady else {
            switch type {
            case "probe": answerProbe()
            default: handshake.handle(type, json)
            }
            return
        }
        switch type {
        case "set", "remove", "flash", "attention":
            handleItem(type, json)
        default:
            // 규약: 모르는 type은 error로 알리고 무시한다 (PROTOCOL.md 7.1)
            send(["type": "error", "code": "unknown-type", "message": "unknown type \(type)"])
        }
    }

    private func handleItem(_ type: String, _ json: [String: Any]) {
        let itemID = json["item"] as? String ?? ""
        guard !itemID.isEmpty, itemID.count <= TrayStore.maxItemIDLength else {
            close()
            return
        }
        items.handle(type, item: itemID, json)
    }

    /// 다른 호스트가 켜지기 전에 확인하러 온 것. 앱으로 취급하지 않고 답만 하고 끊는다.
    private func answerProbe() {
        send(HostProtocol.hostMessage) { [weak self] in self?.close() }
    }

    /// 처음 보는 앱: 답을 받을 때까지 줄에 대기 자리를 둔다. 허용되면 becomeReady가 같은 id로 바꿔 넣는다.
    func showPending(_ peer: PeerIdentity) {
        var slot = AppSlot(id: id, key: peer.key, name: peer.name, isUnsigned: peer.isUnsigned)
        slot.pendingPeer = peer
        store.addSlot(slot)
    }

    /// 인증이 끝난 연결. 이때부터 줄에 자리를 만들고 아이템 메시지를 받는다.
    func becomeReady(_ peer: PeerIdentity) {
        appKey = peer.key
        isReady = true
        store.addSlot(AppSlot(id: id, key: peer.key, name: peer.name, isUnsigned: peer.isUnsigned))
        onIdentified?(self)
        send(["type": "ready"])
    }
}
