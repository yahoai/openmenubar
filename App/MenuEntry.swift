import Foundation

/// 앱이 보낸 메뉴 항목. 항목, 섹션 제목, 구분선, 하위 메뉴.
struct MenuEntry {
    let id: String?
    let title: String
    let key: String?
    let checked: Bool
    let enabled: Bool
    let isHeader: Bool
    let isSeparator: Bool
    let submenu: [MenuEntry]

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
    }
}
