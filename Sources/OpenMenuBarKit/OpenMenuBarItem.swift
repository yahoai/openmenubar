import Foundation

/// OpenMenuBar 줄에 올릴 아이템. 아이콘은 SF Symbol 이름이나 PNG(template으로 그려짐) 중 하나.
public struct OpenMenuBarItem {
    /// menu: 누르면 호스트가 menu를 그린다. event: onClick으로 아이템 좌표를 받아 앱이 자기 창을 띄운다.
    public enum Action: String {
        case menu
        case event
    }

    public var id: String
    public var symbol: String?
    public var png: Data?
    public var title: String?
    public var menu: [OpenMenuBarMenuEntry]
    public var action: Action

    public init(
        id: String,
        symbol: String? = nil,
        png: Data? = nil,
        title: String? = nil,
        menu: [OpenMenuBarMenuEntry] = [],
        action: Action = .menu
    ) {
        self.id = id
        self.symbol = symbol
        self.png = png
        self.title = title
        self.menu = menu
        self.action = action
    }

    var json: [String: Any] {
        var icon: Any = NSNull()
        if let symbol {
            icon = ["symbol": symbol]
        } else if let png {
            icon = ["png": png.base64EncodedString()]
        }
        return [
            "type": "set",
            "item": id,
            "icon": icon,
            "title": title ?? NSNull(),
            "menu": menu.map(\.json),
            "action": action.rawValue,
        ]
    }
}
