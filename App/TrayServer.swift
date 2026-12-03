import Foundation
import Network

/// 127.0.0.1:47621에서 앱 연결을 받는다. 앱끼리는 통신하지 않고, 이벤트는 그 아이템을 가진 연결로만 간다.
final class TrayServer {
    static let port: NWEndpoint.Port = 47621

    private let store: TrayStore
    private var listener: NWListener?
    private var clients: [UUID: ClientConnection] = [:]

    init(store: TrayStore) {
        self.store = store
        store.onMenuSelect = { [weak self] slotID, itemID, menuID in
            self?.clients[slotID]?.send(["type": "menu", "item": itemID, "id": menuID])
        }
        store.onItemClick = { [weak self] slotID, itemID, anchor in
            let rect: [String: Any] = [
                "x": anchor.origin.x, "y": anchor.origin.y, "w": anchor.width, "h": anchor.height,
            ]
            self?.clients[slotID]?.send(["type": "click", "item": itemID, "button": "left", "anchor": rect])
        }
    }

    func start() {
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: Self.port)
        params.allowLocalEndpointReuse = true
        do {
            listener = try NWListener(using: params)
        } catch {
            NSLog("OpenMenuBar: listener 생성 실패 \(error)")
            return
        }
        listener?.stateUpdateHandler = { state in
            NSLog("OpenMenuBar: listener \(state)")
            if case .ready = state {
                Self.announceReady()
            }
        }
        listener?.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
        listener?.start(queue: .main)
    }

    /// 앱이 먼저 떠 있으면 재시도 간격을 기다리지 않고 바로 붙도록 알린다.
    /// userInfo가 없는 신호라 sandbox 앱도 받을 수 있다.
    private static func announceReady() {
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name("com.kolee.openmenubar.ready"),
            object: nil,
            userInfo: nil,
            deliverImmediately: true
        )
    }

    private func accept(_ connection: NWConnection) {
        let client = ClientConnection(connection: connection, store: store)
        clients[client.id] = client
        client.onIdentified = { [weak self] client in self?.closeDuplicates(of: client) }
        client.onClose = { [weak self] id in self?.clients[id] = nil }
        client.start()
    }

    /// 같은 앱이 새로 연결하면 이전 연결을 끊는다.
    private func closeDuplicates(of client: ClientConnection) {
        for other in clients.values where other.id != client.id && other.appKey == client.appKey {
            other.close()
        }
    }
}
