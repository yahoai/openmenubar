import Foundation

/// 연결 하나의 아이템 메시지(set, remove, flash, attention)를 한도에 맞춰 TrayStore에 반영한다 (PROTOCOL.md 7.1, 8).
final class ItemMessages {
    /// 앱당 보관하는 아이템 수의 상한. 줄에는 앞의 몇 개만 그리고 나머지는 +N으로 접는다.
    static let maxItems = 16
    /// set은 아이템당 초당 4번
    static let setInterval: TimeInterval = 0.25
    /// flash, attention은 앱당 이 간격에 한 번
    static let flashInterval: TimeInterval = 10
    static let attentionInterval: TimeInterval = 30

    private let store: TrayStore
    private let slotID: UUID
    private let sendError: (_ code: String, _ message: String) -> Void
    private var lastSet: [String: Date] = [:]
    private var pendingSet: [String: [String: Any]] = [:]
    /// "flash", "attention"을 마지막으로 받아들인 시각
    private var lastAccepted: [String: Date] = [:]

    init(store: TrayStore, slotID: UUID, sendError: @escaping (_ code: String, _ message: String) -> Void) {
        self.store = store
        self.slotID = slotID
        self.sendError = sendError
    }

    func handle(_ type: String, item itemID: String, _ json: [String: Any]) {
        switch type {
        case "set":
            set(itemID, json)
        case "remove":
            pendingSet[itemID] = nil
            store.removeItem(itemID, in: slotID)
        case "flash":
            guard accepts("flash", itemID, interval: Self.flashInterval) else { return }
            let text = (json["text"] as? String ?? "").prefix(TrayItem.maxTitleLength)
            store.flash(itemID, text: String(text), in: slotID)
        case "attention":
            guard accepts("attention", itemID, interval: Self.attentionInterval) else { return }
            store.attention(itemID, in: slotID)
        default:
            break
        }
    }

    /// 아이템마다 setInterval에 한 번만 반영한다. 그 사이에 온 set은 합쳐 두었다가 마지막 값으로 한 번에 반영한다.
    private func set(_ itemID: String, _ json: [String: Any]) {
        var json = json
        if let problem = ItemLimits.iconProblem(json["icon"]) {
            sendError("icon", problem)
            json["icon"] = nil
        }
        for key in ["menu", "altMenu"] where json.keys.contains(key) {
            json[key] = ItemLimits.cutMenu(json[key])
        }
        if let pending = pendingSet[itemID] {
            pendingSet[itemID] = pending.merging(json) { $1 }
            return
        }
        let wait = (lastSet[itemID]?.timeIntervalSinceNow ?? -Self.setInterval) + Self.setInterval
        guard wait > 0 else {
            apply(itemID, json)
            return
        }
        pendingSet[itemID] = json
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
            guard let self, let json = self.pendingSet.removeValue(forKey: itemID) else { return }
            self.apply(itemID, json)
        }
    }

    private func apply(_ itemID: String, _ json: [String: Any]) {
        let existing = store.item(itemID, in: slotID)
        guard existing != nil || store.itemCount(in: slotID) < Self.maxItems else {
            sendError("items", "item \(itemID) ignored, the limit is \(Self.maxItems) items")
            return
        }
        lastSet[itemID] = Date()
        var item = existing ?? TrayItem(id: itemID)
        item.apply(json)
        store.setItem(item, in: slotID)
    }

    /// 아이템이 있고 앞의 것과 interval 넘게 떨어져 있으면 받아들인다. 아니면 error를 보내고 무시한다.
    private func accepts(_ type: String, _ itemID: String, interval: TimeInterval) -> Bool {
        guard store.item(itemID, in: slotID) != nil else {
            sendError("unknown-item", "\(type) for unknown item \(itemID)")
            return false
        }
        if let last = lastAccepted[type], Date().timeIntervalSince(last) < interval {
            sendError("rate", "\(type) ignored, the limit is once per \(Int(interval)) s")
            return false
        }
        lastAccepted[type] = Date()
        return true
    }
}
