import AppKit

/// 앱이 보낸 메뉴 항목. 항목, 섹션 제목, 구분선, 하위 메뉴.
/// 아이콘은 아이템 아이콘과 같은 모양이고, 한도를 넘거나 깨졌으면 조용히 뺀다 (ITEMS.md 5).
struct MenuEntry {
    let id: String?
    let title: String
    let key: String?
    let checked: Bool
    let enabled: Bool
    let isHeader: Bool
    let isSeparator: Bool
    let submenu: [MenuEntry]
    let image: NSImage?

    init(_ json: [String: Any]) {
        let header = json["header"] as? String
        isHeader = header != nil
        isSeparator = json["separator"] as? Bool ?? false
        title = header ?? json["title"] as? String ?? ""
        id = json["id"] as? String
        key = json["key"] as? String
        checked = json["checked"] as? Bool ?? false
        enabled = json["enabled"] as? Bool ?? true
        submenu = (json["submenu"] as? [[String: Any]] ?? []).map(MenuEntry.init)
        let icon = json["icon"] as? [String: Any]
        image = ItemLimits.iconProblem(icon) == nil ? TrayItem.image(
            symbol: icon?["symbol"] as? String,
            png: (icon?["png"] as? String).flatMap { Data(base64Encoded: $0) },
            template: icon?["template"] as? Bool ?? true
        ) : nil
    }
}
