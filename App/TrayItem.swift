import AppKit

/// 앱이 보낸 아이템 하나. `set`에서 빠진 필드는 이전 값을 유지하고, null이면 지운다.
struct TrayItem {
    static let maxTitleLength = 64
    static let maxIconBytes = 8 * 1024
    static let iconHeight: CGFloat = 16
    static let maxBadgeLength = 3
    static let maxCustomWidth: CGFloat = 400

    let id: String
    var symbol: String?
    var png: Data?
    /// false면 PNG를 제 색으로 그린다 (ITEMS.md 3). SF Symbol은 늘 template.
    var iconTemplate = true
    var title: String?
    /// 숫자 폭을 같게 해서 숫자가 바뀌어도 아이템이 흔들리지 않게 한다 (ITEMS.md 4)
    var monoDigits = false
    var tooltip: String?
    /// 3글자까지. 넘으면 자른다.
    var badge: String?
    /// 0에서 1. nil이면 진행률 바를 그리지 않는다.
    var progress: Double?
    /// "on"이면 true, "off"면 false, 없으면 nil (점을 그리지 않음)
    var dot: Bool?
    var busy = false
    var menu: [MenuEntry] = []
    /// 오른쪽 클릭 메뉴. 비어 있으면 오른쪽 클릭도 click 이벤트(button "right")로 보낸다.
    var altMenu: [MenuEntry] = []
    var acceptsDrop = false
    /// custom 아이템이면 앱이 직접 그릴 칸의 너비 (ITEMS.md 6). 호스트는 칸만 비워 둔다.
    var customWidth: CGFloat?
    /// "menu": 호스트가 menu를 그린다. "event": click 이벤트만 보내고 앱이 자기 창을 띄운다.
    var sendsClick = false
    /// flash로 잠깐 보이는 글자. 보이는 동안만 값이 있다.
    var flashText: String?
    /// attention: 이 시각 전까지 깜빡인다.
    var attentionUntil: Date?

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
            iconTemplate = icon?["template"] as? Bool ?? true
        }
        if json.keys.contains("title") {
            title = (json["title"] as? String).map { String($0.prefix(Self.maxTitleLength)) }
        }
        if json.keys.contains("action") {
            sendsClick = json["action"] as? String == "event"
        }
        if json.keys.contains("menu") {
            menu = Self.entries(json["menu"])
        }
        if json.keys.contains("custom") {
            customWidth = ((json["custom"] as? [String: Any])?["width"] as? Double)
                .map { min(max(CGFloat($0), 1), Self.maxCustomWidth).rounded() }
        }
        applyState(json)
    }

    /// 배지, 진행률, 점 같은 상태 필드. null이면 지운다.
    private mutating func applyState(_ json: [String: Any]) {
        if json.keys.contains("tooltip") {
            tooltip = json["tooltip"] as? String
        }
        if json.keys.contains("badge") {
            badge = (json["badge"] as? String)
                .map { String($0.prefix(Self.maxBadgeLength)) }
                .flatMap { $0.isEmpty ? nil : $0 }
        }
        if json.keys.contains("progress") {
            progress = (json["progress"] as? Double).map { min(max($0, 0), 1) }
        }
        if json.keys.contains("dot") {
            dot = (json["dot"] as? String).flatMap { ["on": true, "off": false][$0] }
        }
        if json.keys.contains("monoDigits") {
            monoDigits = json["monoDigits"] as? Bool ?? false
        }
        if json.keys.contains("busy") {
            busy = json["busy"] as? Bool ?? false
        }
        if json.keys.contains("altMenu") {
            altMenu = Self.entries(json["altMenu"])
        }
        if json.keys.contains("acceptsDrop") {
            acceptsDrop = json["acceptsDrop"] as? Bool ?? false
        }
    }

    private static func entries(_ value: Any?) -> [MenuEntry] {
        (value as? [[String: Any]] ?? []).map(MenuEntry.init)
    }

    /// 지금 글자 자리에 보일 것: 알림 글이 있으면 그것, 없으면 title
    var shownTitle: String? {
        flashText ?? title
    }

    var isBlinking: Bool {
        attentionUntil.map { Date() < $0 } ?? false
    }

    var image: NSImage? {
        Self.image(symbol: symbol, png: png, template: iconTemplate)
    }

    /// 아이템과 메뉴 항목의 아이콘. PNG는 template이면 메뉴바처럼 단색으로 그린다.
    /// 비율은 유지하고 높이만 16pt로 맞춘다.
    static func image(symbol: String?, png: Data?, template: Bool) -> NSImage? {
        if let symbol {
            return NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        }
        guard let png, let image = NSImage(data: png), image.size.height > 0 else { return nil }
        image.isTemplate = template
        let ratio = image.size.width / image.size.height
        image.size = NSSize(width: iconHeight * ratio, height: iconHeight)
        return image
    }
}
