import Foundation

/// 연결된 앱들의 아이템 상태. 메인 스레드에서만 쓴다.
/// 앱당 아이템은 다 보관한다. 줄에 몇 개를 그릴지는 UI가 정한다.
final class TrayStore {
    static let maxItemsPerApp = 2
    static let maxItemIDLength = 32
    /// flash 글자가 보이는 시간 (PROTOCOL.md 8)
    static let flashDuration: TimeInterval = 4
    /// attention 3번 깜빡이는 시간 (PROTOCOL.md 8)
    static let attentionDuration: TimeInterval = 3

    private(set) var slots: [AppSlot] = []
    var onChange: (() -> Void)?
    var onMenuSelect: ((_ slotID: UUID, _ itemID: String, _ menuID: String) -> Void)?
    /// anchor: 아이템의 화면 좌표 (AppKit 전역 좌표, 포인트). button: "left"/"right". modifiers: "command" 등
    var onItemClick: (
        (_ slotID: UUID, _ itemID: String, _ anchor: NSRect, _ button: String, _ modifiers: [String]) -> Void
    )?
    var onDrop: ((_ slotID: UUID, _ itemID: String, _ paths: [String]) -> Void)?
    /// custom 아이템의 칸이 바뀌었을 때 그 앱에 보낼 frame 메시지 (ITEMS.md 6.2)
    var onFrame: ((_ slotID: UUID, _ message: [String: Any]) -> Void)?

    /// 같은 id가 있으면 바꿔 넣는다 (허용 대기 자리가 진짜 자리로 바뀔 때)
    func addSlot(_ slot: AppSlot) {
        if let index = slots.firstIndex(where: { $0.id == slot.id }) {
            slots[index] = slot
        } else {
            slots.append(slot)
        }
        onChange?()
    }

    func removeSlot(_ slotID: UUID) {
        slots.removeAll { $0.id == slotID }
        onChange?()
    }

    func item(_ itemID: String, in slotID: UUID) -> TrayItem? {
        slots.first { $0.id == slotID }?.items.first { $0.id == itemID }
    }

    func itemCount(in slotID: UUID) -> Int {
        slots.first { $0.id == slotID }?.items.count ?? 0
    }

    func setItem(_ item: TrayItem, in slotID: UUID) {
        guard let index = slots.firstIndex(where: { $0.id == slotID }) else { return }
        if let existing = slots[index].items.firstIndex(where: { $0.id == item.id }) {
            slots[index].items[existing] = item
        } else {
            slots[index].items.append(item)
        }
        onChange?()
    }

    func removeItem(_ itemID: String, in slotID: UUID) {
        guard let index = slots.firstIndex(where: { $0.id == slotID }) else { return }
        slots[index].items.removeAll { $0.id == itemID }
        onChange?()
    }

    /// 글자를 잠깐 보여 주고 flashDuration 뒤에 지운다. 간격 제한은 ItemMessages가 건다.
    func flash(_ itemID: String, text: String, in slotID: UUID) {
        update(itemID, in: slotID) { $0.flashText = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.flashDuration) { [weak self] in
            self?.update(itemID, in: slotID) { $0.flashText = nil }
        }
    }

    /// attentionDuration 동안 깜빡이게 하고, 끝나면 지워서 다시 그리게 한다.
    func attention(_ itemID: String, in slotID: UUID) {
        update(itemID, in: slotID) { $0.attentionUntil = Date().addingTimeInterval(Self.attentionDuration) }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.attentionDuration) { [weak self] in
            self?.update(itemID, in: slotID) { $0.attentionUntil = nil }
        }
    }

    private func update(_ itemID: String, in slotID: UUID, _ change: (inout TrayItem) -> Void) {
        guard let slot = slots.firstIndex(where: { $0.id == slotID }),
              let index = slots[slot].items.firstIndex(where: { $0.id == itemID }) else { return }
        change(&slots[slot].items[index])
        onChange?()
    }
}
