import AppKit

/// 앱이 보낸 아이템 하나. `set`에서 빠진 필드는 이전 값을 유지하고, null이면 지운다.
struct TrayItem {
    static let maxTitleLength = 64
    static let maxIconBytes = 8 * 1024
    static let iconHeight: CGFloat = 16

    let id: String
    var symbol: String?
    var png: Data?
    var title: String?
    var menu: [MenuEntry] = []
    /// "menu": 호스트가 menu를 그린다. "event": click 이벤트만 보내고 앱이 자기 창을 띄운다.
    var sendsClick = false

    init(id: String) {
        self.id = id
    }

    mutating func apply(_ json: [String: Any]) {
        if json.keys.contains("icon") {
            let icon = json["icon"] as? [String: Any]
            symbol = icon?["symbol"] as? String
            png = (icon?["png"] as? String)
                .flatMap { Data(base64Encoded: $0) }
                .flatMap { $0.count <= Self.maxIconBytes ? $0 : nil }
        }
        if json.keys.contains("title") {
            title = (json["title"] as? String).map { String($0.prefix(Self.maxTitleLength)) }
        }
        if json.keys.contains("action") {
            sendsClick = json["action"] as? String == "event"
        }
        if json.keys.contains("menu") {
            menu = (json["menu"] as? [[String: Any]] ?? []).map(MenuEntry.init)
        }
    }

    /// 메뉴바처럼 template(단색)으로 그린다. 비율은 유지하고 높이만 16pt로 맞춘다.
    var image: NSImage? {
        if let symbol {
            return NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        }
        guard let png, let image = NSImage(data: png), image.size.height > 0 else { return nil }
        image.isTemplate = true
        let ratio = image.size.width / image.size.height
        image.size = NSSize(width: Self.iconHeight * ratio, height: Self.iconHeight)
        return image
    }
}
