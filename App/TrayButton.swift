import AppKit

/// 메뉴바 아이템처럼 생긴 버튼. 메뉴바처럼 hover엔 그대로이고, 누르는 동안과 메뉴가 열려 있는 동안만 강조한다.
final class TrayButton: NSButton {
    static let maxWidth: CGFloat = 180
    /// 강조 모양. 메뉴바의 눌림 표시처럼 모서리만 살짝 둥근 사각형.
    static let highlightRadius: CGFloat = 5
    static let highlightAlpha: CGFloat = 0.2

    /// 줄의 버튼과 아이템이 같이 쓰는 강조. alpha는 깜박임처럼 따로 정할 때만 넘긴다.
    static func drawHighlight(in rect: NSRect, alpha: CGFloat = highlightAlpha) {
        NSColor.labelColor.withAlphaComponent(alpha).setFill()
        NSBezierPath(roundedRect: rect, xRadius: highlightRadius, yRadius: highlightRadius).fill()
    }

    var onClick: ((TrayButton) -> Void)?
    var isPressed = false {
        didSet { needsDisplay = true }
    }

    private let height: CGFloat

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

    override func draw(_ dirtyRect: NSRect) {
        if isPressed || isHighlighted {
            Self.drawHighlight(in: bounds)
        }
        super.draw(dirtyRect)
    }

    @objc private func clicked() {
        onClick?(self)
    }
}
