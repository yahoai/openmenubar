import AppKit

/// 줄의 내용: 맨 왼쪽 ⌃ 버튼, 앱 아이템들, 맨 오른쪽 … (OpenMenuBar 메뉴).
/// 붙은 앱이 없으면 …만 남긴다 (설정과 종료로 가는 길).
/// 높이는 메뉴바와 같다. 배경 모양과 불투명도는 TrayBackgroundView가 디자인 설정대로 그린다.
/// 라이트/다크는 앱 테마(NSApp.appearance)를 따르고, 노치 디자인만 늘 어둡게 그린다.
final class TrayBarView: NSView {
    /// 메뉴바 높이. 컨트롤러가 화면에 맞춰 정한다.
    var height: CGFloat = 24

    var onHide: (() -> Void)?
    var onMore: ((NSView) -> Void)?
    var onMenuSelect: ((_ slotID: UUID, _ itemID: String, _ menuID: String) -> Void)?
    var onItemClick: ((_ slotID: UUID, _ itemID: String, _ anchor: NSRect) -> Void)?

    private let stack = NSStackView()
    private let background = TrayBackgroundView()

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

        // 배경과 스택은 형제: 불투명도가 배경에만 걸리게
        for view in [background, stack] as [NSView] {
            view.frame = bounds
            view.autoresizingMask = [.width, .height]
            addSubview(view)
        }
    }

    /// 디자인, 위치, 불투명도를 바꾼다. 노치는 테마와 상관없이 검정이라 내용도 어둡게 그린다.
    func applyLook(style: TraySettings.BarStyle, position: TraySettings.Position, opacity: CGFloat) {
        appearance = style == .notch ? NSAppearance(named: .darkAqua) : nil
        background.apply(style: style, position: position, opacity: opacity, height: height)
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
        let label = String(localized: "Hide")
        let chevron = NSImage(systemSymbolName: "chevron.compact.up", accessibilityDescription: label)?
            .withSymbolConfiguration(config)
        let button = TrayButton(image: chevron, title: nil, height: buttonHeight)
        button.contentTintColor = .tertiaryLabelColor
        button.toolTip = String(localized: "Hide for a While")
        button.onClick = { [weak self] _ in self?.onHide?() }
        return button
    }

    private func moreButton() -> TrayButton {
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        let label = String(localized: "OpenMenuBar Menu")
        let ellipsis = NSImage(systemSymbolName: "ellipsis", accessibilityDescription: label)?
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
