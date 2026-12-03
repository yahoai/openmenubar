import AppKit

/// 메뉴바 아이템처럼 생긴 버튼. 평소엔 아이콘과 글자만, hover나 메뉴가 열려 있을 땐 알약 모양 하이라이트.
final class TrayButton: NSButton {
    static let maxWidth: CGFloat = 180

    var onClick: ((TrayButton) -> Void)?
    var isPressed = false {
        didSet { needsDisplay = true }
    }

    private let height: CGFloat
    private var isHovered = false {
        didSet { needsDisplay = true }
    }

    init(image: NSImage?, title: String?, height: CGFloat) {
        self.height = height
        super.init(frame: .zero)
        self.image = image
        self.title = title ?? ""
        isBordered = false
        bezelStyle = .regularSquare
        imagePosition = title == nil ? .imageOnly : .imageLeading
        imageHugsTitle = true
        font = .menuBarFont(ofSize: 0)
        lineBreakMode = .byTruncatingTail
        target = self
        action = #selector(clicked)
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(lessThanOrEqualToConstant: Self.maxWidth).isActive = true
        heightAnchor.constraint(equalToConstant: height).isActive = true
    }

    required init?(coder: NSCoder) {
        nil
    }

    override var intrinsicContentSize: NSSize {
        let size = super.intrinsicContentSize
        guard !title.isEmpty else { return NSSize(width: height + 4, height: size.height) }
        return NSSize(width: size.width + 20, height: size.height)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        ))
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
    }

    override func draw(_ dirtyRect: NSRect) {
        if isHovered || isPressed {
            NSColor.labelColor.withAlphaComponent(isPressed ? 0.16 : 0.09).setFill()
            let radius = bounds.height / 2
            NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
        }
        super.draw(dirtyRect)
    }

    @objc private func clicked() {
        onClick?(self)
    }
}
