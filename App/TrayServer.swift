import Foundation
import Network

/// 127.0.0.1의 후보 포트 하나에서 앱 연결을 받는다. 포트는 HostProbe가 고른다.
/// 앱끼리는 통신하지 않고, 이벤트는 그 아이템을 가진 연결로만 간다.
final class TrayServer {
    private let port: UInt16
    private let store: TrayStore
    private var listener: NWListener?
    private var clients: [UUID: ClientConnection] = [:]

    init(store: TrayStore, port: UInt16) {
        self.store = store
        self.port = port
        store.onMenuSelect = { [weak self] slotID, itemID, menuID in
            self?.clients[slotID]?.send(["type": "menu", "item": itemID, "id": menuID])
        }
        store.onItemClick = { [weak self] slotID, itemID, anchor, button, modifiers in
            let rect: [String: Any] = [
                "x": anchor.origin.x, "y": anchor.origin.y, "w": anchor.width, "h": anchor.height,
            ]
            self?.clients[slotID]?.send([
                "type": "click", "item": itemID, "button": button, "modifiers": modifiers, "anchor": rect,
            ])
        }
        store.onDrop = { [weak self] slotID, itemID, paths in
            self?.clients[slotID]?.send(["type": "drop", "item": itemID, "paths": paths])
        }
        store.onFrame = { [weak self] slotID, message in
            self?.clients[slotID]?.send(message)
        }
        // 설정에서 허용을 거두거나 지우면 그 앱을 바로 줄에서 뺀다.
        AppRegistry.shared.onRevoke = { [weak self] key in
            self?.clients.values.filter { $0.appKey == key }.forEach { $0.close() }
        }
    }

    func start() {
        guard let endpointPort = NWEndpoint.Port(rawValue: port) else { return }
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: endpointPort)
        params.allowLocalEndpointReuse = true
        do {
            listener = try NWListener(using: params)
        } catch {
            NSLog("OpenMenuBar: listener 생성 실패 \(error)")
            return
        }
        listener?.stateUpdateHandler = { [unowned self] state in
            NSLog("OpenMenuBar: listener \(state) port=\(self.port)")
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
            HostProtocol.readyNotification,
            object: nil,
            userInfo: nil,
            deliverImmediately: true
        )
    }

    private func accept(_ connection: NWConnection) {
        let client = ClientConnection(connection: connection, store: store, serverPort: port)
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
