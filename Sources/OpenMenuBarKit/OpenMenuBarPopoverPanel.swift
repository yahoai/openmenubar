import AppKit

/// 팝오버 창. 메뉴바 window 스타일처럼 둥근 반투명 창이고, 앱을 활성화하지 않고도 키 창이 된다.
/// 내용 안에서 NSApp.keyWindow?.close()를 불러도 닫히도록 키 창이 된다 (MenuBarExtra와 같은 동작).
final class OpenMenuBarPopoverPanel: NSPanel {
    static let cornerRadius: CGFloat = 12

    var onClose: (() -> Void)?

    init(content: NSView) {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isReleasedWhenClosed = false
        level = .popUpMenu
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        collectionBehavior = [.canJoinAllSpaces, .transient]

        let effect = NSVisualEffectView()
        effect.material = .menu
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = Self.cornerRadius
        effect.layer?.cornerCurve = .continuous
        effect.layer?.masksToBounds = true
        content.frame = effect.bounds
        content.autoresizingMask = [.width, .height]
        effect.addSubview(content)
        contentView = effect
    }

    override var canBecomeKey: Bool {
        true
    }

    override func close() {
        super.close()
        let handler = onClose
        onClose = nil
        handler?()
    }
}
