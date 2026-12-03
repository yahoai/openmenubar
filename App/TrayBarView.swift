import AppKit

/// 줄의 내용: 맨 왼쪽 ⌃ 버튼, 앱 아이템들, 맨 오른쪽 … (OpenMenuBar 메뉴).
/// 붙은 앱이 없으면 …만 남긴다 (설정과 종료로 가는 길).
/// 메뉴바 오른쪽 끝에 매달린 탭 모양: 높이는 메뉴바와 같고, 왼쪽 아래만 둥글다. 라이트/다크는 시스템을 따른다.
final class TrayBarView: NSView {
    static let cornerRadius: CGFloat = 10

    /// 메뉴바 높이. 컨트롤러가 화면에 맞춰 정한다.
    var height: CGFloat = 24

    var onHide: (() -> Void)?
    var onMore: ((NSView) -> Void)?
    var onMenuSelect: ((_ slotID: UUID, _ itemID: String, _ menuID: String) -> Void)?
    var onItemClick: ((_ slotID: UUID, _ itemID: String, _ anchor: NSRect) -> Void)?

    private let stack = NSStackView()

    /// 패널 너비. 배경이 내용을 감싸므로 스택 크기로 정한다.
    var preferredWidth: CGFloat {
        stack.fittingSize.width
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 2
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 6, bottom: 0, right: 8)

        let effect = NSVisualEffectView()
        effect.material = .menu
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = Self.cornerRadius
        effect.layer?.cornerCurve = .continuous
        effect.layer?.maskedCorners = [.layerMinXMinYCorner]
        effect.frame = bounds
        effect.autoresizingMask = [.width, .height]
        stack.frame = effect.bounds
        stack.autoresizingMask = [.width, .height]
        effect.addSubview(stack)
        addSubview(effect)
    }

    required init?(coder: NSCoder) {
        nil
    }

    func render(_ slots: [AppSlot]) {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if !slots.isEmpty {
            stack.addArrangedSubview(hideButton())
        }
        for slot in slots {
            for item in slot.items.prefix(TrayStore.maxItemsPerApp) {
                stack.addArrangedSubview(button(for: item, in: slot))
            }
        }
        stack.addArrangedSubview(moreButton())
    }

    private var buttonHeight: CGFloat {
        height - 6
    }

    private func hideButton() -> TrayButton {
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        let chevron = NSImage(systemSymbolName: "chevron.compact.up", accessibilityDescription: "올리기")?
            .withSymbolConfiguration(config)
        let button = TrayButton(image: chevron, title: nil, height: buttonHeight)
        button.contentTintColor = .tertiaryLabelColor
        button.toolTip = "위로 올리기"
        button.onClick = { [weak self] _ in self?.onHide?() }
        return button
    }

    private func moreButton() -> TrayButton {
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        let ellipsis = NSImage(systemSymbolName: "ellipsis", accessibilityDescription: "OpenMenuBar 메뉴")?
            .withSymbolConfiguration(config)
        let button = TrayButton(image: ellipsis, title: nil, height: buttonHeight)
        button.contentTintColor = .secondaryLabelColor
        button.toolTip = "OpenMenuBar"
        button.onClick = { [weak self] button in self?.onMore?(button) }
        return button
    }

    private func button(for item: TrayItem, in slot: AppSlot) -> TrayButton {
        let button = TrayButton(image: item.image, title: item.title, height: buttonHeight)
        button.toolTip = slot.name
        button.onClick = { [weak self] button in
            guard let self else { return }
            if item.sendsClick {
                let inWindow = button.convert(button.bounds, to: nil)
                let anchor = button.window?.convertToScreen(inWindow) ?? .zero
                self.onItemClick?(slot.id, item.id, anchor)
                return
            }
            guard !item.menu.isEmpty else { return }
            let builder = MenuBuilder { [weak self] menuID in
                self?.onMenuSelect?(slot.id, item.id, menuID)
            }
            let point = NSPoint(x: 0, y: button.isFlipped ? button.bounds.maxY + 5 : -5)
            button.isPressed = true
            builder.menu(item.menu).popUp(positioning: nil, at: point, in: button)
            button.isPressed = false
        }
        return button
    }
}
