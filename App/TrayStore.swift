import Foundation

/// 연결된 앱들의 아이템 상태. 메인 스레드에서만 쓴다.
final class TrayStore {
    static let maxItemsPerApp = 2
    static let maxItemIDLength = 32

    private(set) var slots: [AppSlot] = []
    var onChange: (() -> Void)?
    var onMenuSelect: ((_ slotID: UUID, _ itemID: String, _ menuID: String) -> Void)?
    /// anchor: 아이템의 화면 좌표 (AppKit 전역 좌표, 포인트)
    var onItemClick: ((_ slotID: UUID, _ itemID: String, _ anchor: NSRect) -> Void)?

    func addSlot(_ slot: AppSlot) {
        slots.append(slot)
        onChange?()
    }

    func removeSlot(_ slotID: UUID) {
        slots.removeAll { $0.id == slotID }
        onChange?()
    }

    func item(_ itemID: String, in slotID: UUID) -> TrayItem? {
        slots.first { $0.id == slotID }?.items.first { $0.id == itemID }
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
}
