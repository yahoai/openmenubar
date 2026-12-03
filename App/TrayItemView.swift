import AppKit

/// 줄의 아이템 하나. 왼쪽부터 아이콘, 글자(알림 글이 있으면 그것), 진행률, 배지, 상태 점, 작업 중 표시.
/// 색이 라이트/다크를 따라가도록 그릴 때마다 직접 그린다. 작업 중 표시만 시스템 스피너를 쓴다.
/// 너비가 모자라면(앱별 180pt) 글자만 줄어들고 말줄임이 붙는다.
/// 클릭은 손을 뗄 때 보낸다. 누른 채 끌면 앱 순서 바꾸기가 시작된다.
/// custom 아이템은 아무것도 그리지 않고 클릭도 받지 않는 빈칸이다. 앱 창이 그 위에 그리고,
/// ⌘를 누르는 동안만 앱 창이 마우스를 통과시켜 여기서 끌기(순서 바꾸기)가 시작된다 (ITEMS.md 6.3).
final class TrayItemView: NSView {
    static let padding: CGFloat = 7
    static let gap: CGFloat = 5
    static let progressSize = NSSize(width: 36, height: 4)
    static let dotSize: CGFloat = 6
    static let spinnerSize: CGFloat = 12
    static let badgeHeight: CGFloat = 13
    static let blinkInterval: TimeInterval = 0.3
    static let dragThreshold: CGFloat = 3

    private enum Part {
        case icon(NSImage), title(String), progress(Double), badge(String), dot(Bool), busy
    }

    let item: TrayItem
    /// button: "left" 또는 "right"
    var onClick: ((_ view: TrayItemView, _ event: NSEvent, _ button: String) -> Void)?
    var onDragStart: ((_ mouseDown: NSEvent) -> Void)?
    var isPressed = false {
        didSet { needsDisplay = true }
    }

    private let height: CGFloat
    private let parts: [Part]
    private let spinner = NSProgressIndicator()
    private var mouseDown: NSEvent? {
        didSet { needsDisplay = true }
    }
    private var blinkTimer: Timer?

    init(item: TrayItem, height: CGFloat) {
        self.item = item
        self.height = height
        parts = Self.parts(of: item)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: height).isActive = true
        if item.busy {
            spinner.style = .spinning
            spinner.controlSize = .small
            addSubview(spinner)
            spinner.startAnimation(nil)
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.menuButton)
        setAccessibilityLabel(item.shownTitle ?? item.tooltip ?? item.id)
    }

    required init?(coder: NSCoder) {
        nil
    }

    private static func parts(of item: TrayItem) -> [Part] {
        var parts: [Part] = []
        guard item.customWidth == nil else { return parts }
        if let image = item.image { parts.append(.icon(image)) }
        if let title = item.shownTitle, !title.isEmpty { parts.append(.title(title)) }
        if let progress = item.progress { parts.append(.progress(progress)) }
        if let badge = item.badge { parts.append(.badge(badge)) }
        if let dot = item.dot { parts.append(.dot(dot)) }
        if item.busy { parts.append(.busy) }
        return parts
    }

    // MARK: 크기

    private var titleAttributes: [NSAttributedString.Key: Any] {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        let menuFont = NSFont.menuBarFont(ofSize: 0)
        let font = item.monoDigits
            ? NSFont.monospacedDigitSystemFont(ofSize: menuFont.pointSize, weight: .regular)
            : menuFont
        return [.font: font, .foregroundColor: NSColor.labelColor, .paragraphStyle: style]
    }

    private static var badgeAttributes: [NSAttributedString.Key: Any] {
        [.font: NSFont.systemFont(ofSize: 10, weight: .semibold), .foregroundColor: NSColor.windowBackgroundColor]
    }

    /// 글자를 뺀 부분의 너비. 글자는 여기서 남는 만큼 쓴다.
    private func naturalWidth(of part: Part) -> CGFloat {
        switch part {
        case .icon(let image): image.size.width
        case .title(let text): ceil((text as NSString).size(withAttributes: titleAttributes).width)
        case .progress: Self.progressSize.width
        case .badge(let text):
            max(Self.badgeHeight, ceil((text as NSString).size(withAttributes: Self.badgeAttributes).width) + 8)
        case .dot: Self.dotSize
        case .busy: Self.spinnerSize
        }
    }

    /// 글자를 뺀 너비. 자리가 모자라면 TraySlotView가 이 위로 글자만 줄인다.
    var fixedWidth: CGFloat {
        if let width = item.customWidth { return width }
        let others = parts.filter { if case .title = $0 { false } else { true } }
        return Self.padding * 2 + others.map(naturalWidth).reduce(0, +) + Self.gap * CGFloat(max(parts.count - 1, 0))
    }

    override var intrinsicContentSize: NSSize {
        if let width = item.customWidth { return NSSize(width: width, height: height) }
        var title: CGFloat = 0
        for part in parts {
            if case .title = part { title = naturalWidth(of: part) }
        }
        return NSSize(width: max(fixedWidth + title, height + 4), height: height)
    }

    /// 부분마다 자리. 글자는 bounds에서 나머지를 모두 받는다.
    private func frames() -> [(Part, NSRect)] {
        let titleWidth = max(bounds.width - fixedWidth, 0)
        let used = parts.map { if case .title = $0 { titleWidth } else { naturalWidth(of: $0) } }
        let total = used.reduce(0, +) + Self.gap * CGFloat(max(parts.count - 1, 0))
        var x = max(Self.padding, (bounds.width - total) / 2)
        return zip(parts, used).map { part, width in
            let partHeight: CGFloat = switch part {
            case .icon(let image): image.size.height
            case .title: ceil(NSFont.menuBarFont(ofSize: 0).boundingRectForFont.height)
            case .progress: Self.progressSize.height
            case .badge: Self.badgeHeight
            case .dot: Self.dotSize
            case .busy: Self.spinnerSize
            }
            let rect = NSRect(x: x, y: ((bounds.height - partHeight) / 2).rounded(), width: width, height: partHeight)
            x += width + Self.gap
            return (part, rect)
        }
    }

    override func layout() {
        super.layout()
        for case (.busy, let rect) in frames() {
            spinner.frame = rect
        }
    }

    // MARK: 그리기

    override func draw(_ dirtyRect: NSRect) {
        guard item.customWidth == nil else { return }
        let blinkOn = item.isBlinking && Int(Date().timeIntervalSinceReferenceDate / Self.blinkInterval) % 2 == 0
        // 메뉴바처럼 hover엔 그대로, 누르는 동안과 메뉴가 열려 있는 동안만 강조
        if isPressed || mouseDown != nil {
            TrayButton.drawHighlight(in: bounds)
        } else if blinkOn {
            TrayButton.drawHighlight(in: bounds, alpha: 0.3)
        }
        for (part, rect) in frames() {
            draw(part, in: rect)
        }
    }

    private func draw(_ part: Part, in rect: NSRect) {
        switch part {
        case .icon(let image):
            Self.tinted(image).draw(in: rect)
        case .title(let text):
            // 잘려야 하는데 말줄임표도 못 그릴 만큼 좁으면 글자를 빼서 반쪽 글자가 보이지 않게.
            // 다 들어가는 짧은 글자("3", "B")는 좁아도 그린다.
            guard rect.width >= 12 || rect.width >= naturalWidth(of: part) else { return }
            NSAttributedString(string: text, attributes: titleAttributes).draw(in: rect)
        case .progress(let value):
            let radius = rect.height / 2
            NSColor.labelColor.withAlphaComponent(0.25).setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            NSColor.labelColor.setFill()
            var filled = rect
            filled.size.width = rect.width * value
            NSBezierPath(roundedRect: filled, xRadius: radius, yRadius: radius).fill()
        case .badge(let text):
            NSColor.labelColor.setFill()
            NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2).fill()
            let size = (text as NSString).size(withAttributes: Self.badgeAttributes)
            let origin = NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2)
            (text as NSString).draw(at: origin, withAttributes: Self.badgeAttributes)
        case .dot(let isOn):
            (isOn ? NSColor.labelColor : NSColor.tertiaryLabelColor).setFill()
            NSBezierPath(ovalIn: rect).fill()
        case .busy:
            break
        }
    }

    /// template 이미지를 지금 모양(라이트/다크)의 글자색으로 칠한다. 알파만 쓴다.
    /// 글자색을 먼저 채우고 이미지 알파로 잘라 낸다 (위에 덮어 칠하면 글자색이 반투명이라 원래 색이 비친다).
    private static func tinted(_ image: NSImage) -> NSImage {
        guard image.isTemplate else { return image }
        return NSImage(size: image.size, flipped: false) { rect in
            NSColor.labelColor.set()
            rect.fill()
            image.draw(in: rect, from: .zero, operation: .destinationIn, fraction: 1)
            return true
        }
    }

    // MARK: 깜박임

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        blinkTimer?.invalidate()
        blinkTimer = nil
        guard window != nil, item.isBlinking else { return }
        let interval = Self.blinkInterval / 2
        blinkTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] timer in
            guard let self else { return timer.invalidate() }
            self.needsDisplay = true
            if !self.item.isBlinking {
                timer.invalidate()
            }
        }
    }

    // MARK: 마우스

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    /// 스피너 위를 눌러도 아이템이 받는다
    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    override func mouseDown(with event: NSEvent) {
        mouseDown = event
    }

    override func mouseDragged(with event: NSEvent) {
        guard let down = mouseDown else { return }
        let moved = hypot(event.locationInWindow.x - down.locationInWindow.x,
                          event.locationInWindow.y - down.locationInWindow.y)
        guard moved >= Self.dragThreshold else { return }
        mouseDown = nil
        onDragStart?(down)
    }

    override func mouseUp(with event: NSEvent) {
        guard mouseDown != nil else { return }
        mouseDown = nil
        guard item.customWidth == nil, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        onClick?(self, event, "left")
    }

    override func rightMouseDown(with event: NSEvent) {
        guard item.customWidth == nil else { return }
        onClick?(self, event, "right")
    }
}
