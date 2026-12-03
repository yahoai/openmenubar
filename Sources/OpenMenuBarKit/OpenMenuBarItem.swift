import Foundation

/// OpenMenuBar 줄에 올릴 아이템. 아이콘은 SF Symbol 이름이나 PNG 중 하나.
/// 새 필드는 호스트가 그 기능을 알릴 때만 보낸다 (ITEMS.md 1). 모르는 호스트에선 색 아이콘은 단색으로, 나머지는 빠진다.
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
    /// false면 PNG를 제 색으로 그린다 (color-icon). 기본은 메뉴바처럼 단색.
    public var iconTemplate: Bool
    /// 숫자 폭을 같게 해서 숫자가 바뀌어도 아이템이 흔들리지 않게 한다 (mono-digits)
    public var monoDigits: Bool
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
        customWidth: CGFloat? = nil,
        iconTemplate: Bool = true,
        monoDigits: Bool = false
    ) {
        self.id = id
        self.symbol = symbol
        self.png = png
        self.title = title
        self.menu = menu
        self.action = action
        self.customWidth = customWidth
        self.iconTemplate = iconTemplate
        self.monoDigits = monoDigits
    }

    /// 이 SDK가 아는 기능 전부. 바뀐 게 있는지 비교할 때 쓴다.
    static let knownFeatures: Set<String> = ["color-icon", "mono-digits", "menu-icon", "custom"]

    func json(features: Set<String>) -> [String: Any] {
        var icon: Any = NSNull()
        if let symbol {
            icon = ["symbol": symbol]
        } else if let png {
            var pngIcon: [String: Any] = ["png": png.base64EncodedString()]
            if features.contains("color-icon") && !iconTemplate {
                pngIcon["template"] = false
            }
            icon = pngIcon
        }
        var json: [String: Any] = [
            "type": "set",
            "item": id,
            "icon": icon,
            "title": title ?? NSNull(),
            "menu": menu.map { $0.json(features: features) },
            "action": action.rawValue,
        ]
        // feature가 없는 호스트에는 아예 보내지 않으므로 (OpenMenuBar.canSend) null로 지울 일이 없다
        if let customWidth {
            json["custom"] = ["width": customWidth]
        }
        if features.contains("mono-digits") {
            json["monoDigits"] = monoDigits
        }
        return json
    }
}
