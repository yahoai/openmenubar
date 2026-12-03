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
    /// 있으면 custom 아이템: 호스트는 이 너비의 빈칸을 두고 앱이 그 위에 직접 그린다 (ITEMS.md 6).
    /// 보통은 OpenMenuBarCustomItem이 채운다.
    public var customWidth: CGFloat?

    public init(
        id: String,
        symbol: String? = nil,
        png: Data? = nil,
        title: String? = nil,
        menu: [OpenMenuBarMenuEntry] = [],
        action: Action = .menu,
        customWidth: CGFloat? = nil
    ) {
        self.id = id
        self.symbol = symbol
        self.png = png
        self.title = title
        self.menu = menu
        self.action = action
        self.customWidth = customWidth
    }

    var json: [String: Any] {
        var icon: Any = NSNull()
        if let symbol {
            icon = ["symbol": symbol]
        } else if let png {
            icon = ["png": png.base64EncodedString()]
        }
        var json: [String: Any] = [
            "type": "set",
            "item": id,
            "icon": icon,
            "title": title ?? NSNull(),
            "menu": menu.map(\.json),
            "action": action.rawValue,
        ]
        // feature가 없는 호스트에는 아예 보내지 않으므로 (OpenMenuBar.canSend) null로 지울 일이 없다
        if let customWidth {
            json["custom"] = ["width": customWidth]
        }
        return json
    }
}
