import Foundation

/// 메뉴 항목. key는 표시용 단축키 문자열 (예: "⌘N"). symbol은 항목 앞 SF Symbol (menu-icon 기능이 있는 호스트만).
public enum OpenMenuBarMenuEntry {
    case item(
        id: String, title: String, key: String? = nil, checked: Bool = false, enabled: Bool = true,
        symbol: String? = nil
    )
    case header(String)
    case separator

    func json(features: Set<String>) -> [String: Any] {
        switch self {
        case let .item(id, title, key, checked, enabled, symbol):
            var json: [String: Any] = ["id": id, "title": title, "checked": checked, "enabled": enabled]
            json["key"] = key
            if let symbol, features.contains("menu-icon") {
                json["icon"] = ["symbol": symbol]
            }
            return json
        case let .header(title):
            return ["header": title]
        case .separator:
            return ["separator": true]
        }
    }
}
