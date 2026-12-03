import Foundation

/// 메뉴 항목. key는 표시용 단축키 문자열 (예: "⌘N").
public enum OpenMenuBarMenuEntry {
    case item(id: String, title: String, key: String? = nil, checked: Bool = false, enabled: Bool = true)
    case header(String)
    case separator

    var json: [String: Any] {
        switch self {
        case let .item(id, title, key, checked, enabled):
            var json: [String: Any] = ["id": id, "title": title, "checked": checked, "enabled": enabled]
            json["key"] = key
            return json
        case let .header(title):
            return ["header": title]
        case .separator:
            return ["separator": true]
        }
    }
}
