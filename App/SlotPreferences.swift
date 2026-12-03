import Foundation

/// 줄에 놓이는 앱의 순서와 숨긴 앱. 연결 id는 매번 바뀌므로 등록 키(AppSlot.key)로 저장한다.
/// 값을 바꾸면 UserDefaults 변경 알림으로 줄이 다시 그려진다.
enum SlotPreferences {
    private static let orderKey = "slotOrder"
    private static let hiddenKey = "hiddenApps"

    /// 사용자가 끌어서 정한 순서. 처음 보는 앱은 연결된 순서대로 뒤에 붙는다.
    static var order: [String] {
        get { UserDefaults.standard.stringArray(forKey: orderKey) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: orderKey) }
    }

    /// 숨긴 앱: 등록 키 → 설정에 보여 줄 이름
    static var hiddenApps: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: hiddenKey) as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: hiddenKey) }
    }

    /// 숨긴 앱을 빼고 저장한 순서대로 늘어놓는다.
    static func visible(_ slots: [AppSlot]) -> [AppSlot] {
        let hidden = hiddenApps
        let rank = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        return slots.enumerated()
            .filter { hidden[$0.element.key] == nil }
            .sorted { (rank[$0.element.key] ?? Int.max, $0.offset) < (rank[$1.element.key] ?? Int.max, $1.offset) }
            .map(\.element)
    }

    /// key를 target 앞(또는 뒤)으로 옮긴다. shown: 지금 줄에 보이는 순서 (저장된 적 없는 앱도 자리를 잡게)
    static func move(_ key: String, to target: String, after: Bool, shown: [String]) {
        var list = order
        list.append(contentsOf: shown.filter { !list.contains($0) })
        list.removeAll { $0 == key }
        guard let index = list.firstIndex(of: target) else { return }
        list.insert(key, at: after ? index + 1 : index)
        order = list
    }

    static func hide(_ slot: AppSlot) {
        hiddenApps[slot.key] = slot.name
    }

    static func unhide(_ key: String) {
        hiddenApps[key] = nil
    }
}
