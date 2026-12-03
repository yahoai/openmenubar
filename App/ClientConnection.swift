import Foundation
import Network

/// 앱 하나와의 연결. NDJSON을 줄 단위로 읽어 TrayStore에 반영한다.
/// v0 첫 테스트: 서명으로 앱을 확인만 하고, 허용 창과 토큰(FEAT-003)은 아직 없다.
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
        if isReady {
            store.removeSlot(id)
        }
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
            case "hello": hello(json)
            case "probe": answerProbe()
            default: close()
            }
            return
        }
        switch type {
        case "set", "remove":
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
        if type == "remove" {
            store.removeItem(itemID, in: id)
            return
        }
        var item = store.item(itemID, in: id) ?? TrayItem(id: itemID)
        item.apply(json)
        store.setItem(item, in: id)
    }

    /// 다른 호스트가 켜지기 전에 확인하러 온 것. 앱으로 취급하지 않고 답만 하고 끊는다.
    private func answerProbe() {
        send(HostProtocol.hostMessage) { [weak self] in self?.close() }
    }

    private func hello(_ json: [String: Any]) {
        guard json["v"] as? Int == 0 else {
            send([
                "type": "welcome", "status": "unsupported",
                "versions": HostProtocol.versions, "host": HostProtocol.info,
            ])
            close()
            return
        }
        guard case let .hostPort(_, port) = connection.endpoint,
              let peer = PeerIdentity.find(clientPort: port.rawValue, serverPort: serverPort) else {
            NSLog("OpenMenuBar: 상대 프로세스를 확인하지 못함 \(connection.endpoint)")
            send(["type": "welcome", "status": "denied", "host": HostProtocol.info])
            close()
            return
        }
        NSLog("OpenMenuBar: 연결 \(peer.name) bundle=\(peer.bundleID) team=\(peer.teamID ?? "-") pid=\(peer.pid)")
        appKey = peer.key
        isReady = true
        store.addSlot(AppSlot(id: id, key: peer.key, name: peer.name))
        onIdentified?(self)
        let app: [String: Any] = ["bundleId": peer.bundleID, "teamId": peer.teamID ?? "", "name": peer.name]
        send(["type": "welcome", "status": "known", "host": HostProtocol.info, "app": app])
        send(["type": "ready"])
    }
}
