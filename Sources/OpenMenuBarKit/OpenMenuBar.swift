import Foundation
import Network

/// OpenMenuBar 호스트에 붙는 클라이언트. 메인 스레드에서 쓴다.
/// 앱이 메뉴바 아이콘(NSStatusItem)을 직접 그린다면 그 표시 여부는 showsMenuBarIcon만 따른다.
/// 모드나 isConnected로 직접 계산하지 않는다. 그러면 사용자가 앱을 잃는 경우가 생긴다 (OpenMenuBarFallback).
/// 호스트는 후보 포트(PROTOCOL.md 4.1)를 차례로 두드려 welcome을 준 곳으로 찾는다.
/// 못 찾으면 1초부터 30초까지 간격을 늘리며 다시 시도하고, 호스트가 켜지며 보내는 신호를 받으면 바로 찾는다.
public final class OpenMenuBar {
    public static let candidatePorts: [UInt16] = [47621, 47622, 47623, 47624, 47625]
    /// 이 시간 안에 welcome이 안 오면 규약을 모르는 프로그램으로 보고 다음 포트로 넘어간다.
    static let handshakeTimeout: TimeInterval = 0.5
    /// 호스트가 켜질 때 보내는 신호. userInfo가 없어서 sandbox 앱도 받을 수 있다.
    public static let hostReadyNotification = Notification.Name("openmenubar.host.ready")
    static let maxRetryDelay: TimeInterval = 30

    public var mode: OpenMenuBarMode = .automatic {
        didSet { applyMode() }
    }
    public private(set) var isConnected = false
    /// 호스트가 이 앱의 토큰을 증명하지 못해 연결을 멈췄다 (토큰을 잃은 호스트이거나 가짜 호스트, PROTOCOL.md 6.2).
    /// 메뉴바 아이콘으로 돌아가 있다. 사용자가 원하면 registerAgain()으로 처음부터 다시 등록한다.
    public private(set) var isHostUntrusted = false
    /// 앱의 메뉴바 아이콘을 지금 보여야 하는지. 앱이 아이콘을 직접 그린다면 이 값만 따른다.
    /// 모드, 연결, 끊긴 뒤 유예, 호스트 미설치, 사용자가 앱을 다시 연 경우를 모두 반영한 값이다.
    public var showsMenuBarIcon: Bool { fallback.shows }
    /// showsMenuBarIcon이 바뀔 때. start() 전에 달아 두면 첫 값부터 받는다.
    public var onShowsMenuBarIconChange: ((Bool) -> Void)?
    /// OpenMenuBar 앱이 이 Mac에 설치돼 있는지. 설정 화면에서 안내 문구를 고를 때 쓴다.
    public var isHostInstalled: Bool { OpenMenuBarFallback.isHostInstalled }
    public var onConnectionChange: ((Bool) -> Void)?
    public var onMenu: ((_ itemID: String, _ menuID: String) -> Void)?
    /// action이 event인 아이템을 눌렀을 때. anchor는 아이템의 화면 좌표 (AppKit 전역 좌표).
    public var onClick: ((_ itemID: String, _ anchor: CGRect) -> Void)?
    /// custom 아이템의 칸이 바뀌었을 때 (ITEMS.md 6.2)
    public var onFrame: ((_ itemID: String, _ frame: OpenMenuBarFrame) -> Void)?
    /// 지금 붙은 호스트가 welcome에서 알린 아이템 기능 (PROTOCOL.md 6.3). 연결이 없으면 비어 있다.
    public private(set) var hostFeatures: Set<String> = []

    private var items: [String: OpenMenuBarItem] = [:]
    private var order: [String] = []
    private var connection: NWConnection?
    private var buffer = Data()
    private var retryDelay: TimeInterval = 1
    private var retryWork: DispatchWorkItem?
    private let fallback = OpenMenuBarFallback()
    /// 호스트가 이 앱의 규약 버전을 받지 않았다. 호스트가 다시 켜져 붙을 때까지 메뉴바 아이콘으로 돌아가 있다.
    private var isHostUnsupported = false
    private var isStarted = false
    private var readyObserver: NSObjectProtocol?
    private var portIndex = 0
    private var gotWelcome = false
    private var handshakeWork: DispatchWorkItem?
    private var handshake: OpenMenuBarHandshake?

    public init() {
        fallback.onChange = { [weak self] shows in self?.onShowsMenuBarIconChange?(shows) }
    }

    public func start() {
        guard !isStarted else { return }
        isStarted = true
        readyObserver = DistributedNotificationCenter.default().addObserver(
            forName: Self.hostReadyNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in self?.reconnectNow() }
        applyMode()
        fallback.start()
    }

    public func set(_ item: OpenMenuBarItem) {
        if items[item.id] == nil {
            order.append(item.id)
        }
        items[item.id] = item
        if isConnected && canSend(item) {
            send(item.json(features: hostFeatures))
        }
    }

    /// 지금 호스트가 그 기능을 그리는지. custom이 없으면 OpenMenuBarCustomItem은 메뉴바에 그린다.
    public func supports(_ feature: String) -> Bool {
        hostFeatures.contains(feature)
    }

    /// 호스트가 모르는 custom 아이템은 보내지 않는다. 보내면 빈 아이템이나 아이콘만 남는다 (PROTOCOL.md 6.3).
    private func canSend(_ item: OpenMenuBarItem) -> Bool {
        item.customWidth == nil || supports("custom")
    }

    public func remove(_ itemID: String) {
        items[itemID] = nil
        order.removeAll { $0 == itemID }
        if isConnected {
            send(["type": "remove", "item": itemID])
        }
    }

    /// isHostUntrusted일 때 사용자가 고른 경우에만 부른다. 저장한 토큰을 지우고, 호스트가 다시 허용을 묻게 한다.
    public func registerAgain() {
        OpenMenuBarToken.delete()
        isHostUntrusted = false
        reconnectNow()
    }

    // MARK: - 연결

    private func applyMode() {
        guard isStarted else { return }
        if mode == .menuBar {
            disconnect()
        } else if connection == nil && retryWork == nil {
            connect()
        }
        updateMenuBarIcon()
    }

    private func reconnectNow() {
        guard isStarted, mode != .menuBar, !isConnected else { return }
        retryWork?.cancel()
        retryWork = nil
        retryDelay = 1
        let pending = connection
        connection = nil
        pending?.cancel()
        connect()
    }

    private func disconnect() {
        retryWork?.cancel()
        retryWork = nil
        let current = connection
        connection = nil
        current?.cancel()
        setConnected(false)
    }

    private func connect(portAt index: Int = 0) {
        retryWork = nil
        guard !isHostUntrusted else { return }
        guard index < Self.candidatePorts.count,
              let port = NWEndpoint.Port(rawValue: Self.candidatePorts[index]) else {
            fallback.searchFailed()
            scheduleRetry()
            return
        }
        portIndex = index
        gotWelcome = false
        let conn = NWConnection(host: "127.0.0.1", port: port, using: .tcp)
        connection = conn
        buffer = Data()
        conn.stateUpdateHandler = { [weak self, weak conn] state in
            guard let self, let conn, conn === self.connection else { return }
            switch state {
            case .ready:
                guard let handshake = OpenMenuBarHandshake() else { return self.drop(conn) }
                self.handshake = handshake
                self.send(handshake.hello)
                self.receive(on: conn)
                self.armHandshakeTimeout(for: conn)
            case .failed, .waiting, .cancelled:
                self.drop(conn)
            default:
                break
            }
        }
        conn.start(queue: .main)
    }

    private func armHandshakeTimeout(for conn: NWConnection) {
        let work = DispatchWorkItem { [weak self] in self?.drop(conn) }
        handshakeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.handshakeTimeout, execute: work)
    }

    /// welcome 전에 끊기면 그 포트는 호스트가 아니므로 다음 후보로, welcome 뒤에 끊기면 처음부터 다시 찾는다.
    private func drop(_ conn: NWConnection) {
        guard conn === connection else { return }
        connection = nil
        conn.cancel()
        handshakeWork?.cancel()
        handshakeWork = nil
        if !gotWelcome && portIndex + 1 < Self.candidatePorts.count {
            connect(portAt: portIndex + 1)
            return
        }
        setConnected(false)
        fallback.searchFailed()
        scheduleRetry()
    }

    private func scheduleRetry() {
        guard mode != .menuBar else { return }
        let work = DispatchWorkItem { [weak self] in self?.connect() }
        retryWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + retryDelay, execute: work)
        retryDelay = min(retryDelay * 2, Self.maxRetryDelay)
    }

    private func receive(on conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 16 * 1024) { [weak self] data, _, done, error in
            guard let self, conn === self.connection else { return }
            if let data {
                self.buffer.append(data)
                self.drainLines()
            }
            if done || error != nil {
                self.drop(conn)
            } else {
                self.receive(on: conn)
            }
        }
    }

    private func drainLines() {
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = buffer.subdata(in: buffer.startIndex..<newline)
            buffer.removeSubrange(buffer.startIndex...newline)
            handle(line)
        }
    }

    private func handle(_ line: Data) {
        guard let json = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
              let type = json["type"] as? String else { return }
        guard isConnected else { return handshakeStep(type, json) }
        let itemID = json["item"] as? String ?? ""
        switch type {
        case "menu":
            if let menuID = json["id"] as? String {
                onMenu?(itemID, menuID)
            }
        case "click":
            let anchor = json["anchor"] as? [String: Double] ?? [:]
            let origin = CGPoint(x: anchor["x"] ?? 0, y: anchor["y"] ?? 0)
            let size = CGSize(width: anchor["w"] ?? 0, height: anchor["h"] ?? 0)
            onClick?(itemID, CGRect(origin: origin, size: size))
        case "frame":
            onFrame?(itemID, OpenMenuBarFrame(json))
        default:
            break
        }
    }

    private func handshakeStep(_ type: String, _ json: [String: Any]) {
        if type == "welcome" {
            hostFeatures = Set(json["features"] as? [String] ?? [])
            gotWelcome = true
            handshakeWork?.cancel()
            handshakeWork = nil
        }
        switch handshake?.receive(type, json) ?? .retry {
        case .wait:
            break
        case .send(let message):
            send(message)
        case .ready:
            retryDelay = 1
            isHostUnsupported = false
            order.compactMap { items[$0] }.filter(canSend).forEach { send($0.json(features: hostFeatures)) }
            setConnected(true)
        case .retry:
            if let connection {
                drop(connection)
            }
        case .untrusted:
            isHostUntrusted = true
            disconnect()
            updateMenuBarIcon()
        case .unsupported:
            // 메뉴바 아이콘으로 돌아가 있다가 호스트 시작 신호가 오면 다시 붙어 본다
            isHostUnsupported = true
            disconnect()
            updateMenuBarIcon()
        }
    }

    private func send(_ json: [String: Any]) {
        guard let connection, var data = try? JSONSerialization.data(withJSONObject: json) else { return }
        data.append(0x0A)
        connection.send(content: data, completion: .contentProcessed { _ in })
    }

    // MARK: - 메뉴바 아이콘 폴백

    private func setConnected(_ value: Bool) {
        guard isConnected != value else { return }
        if !value {
            hostFeatures = []
        }
        isConnected = value
        onConnectionChange?(value)
        updateMenuBarIcon()
    }

    private func updateMenuBarIcon() {
        fallback.update(mode: mode, isConnected: isConnected, isHostRefusing: isHostUntrusted || isHostUnsupported)
    }
}
