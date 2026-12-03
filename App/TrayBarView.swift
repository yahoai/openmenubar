import AppKit

/// 줄의 내용: 맨 왼쪽 ⌃ 버튼, 앱 아이템들, 맨 오른쪽 … (OpenMenuBar 메뉴).
/// 붙은 앱이 없으면 …만 남긴다 (설정과 종료로 가는 길).
/// 앱 자리(TraySlotView)를 끌어 놓으면 순서를 저장하고, 파일을 놓으면 acceptsDrop인 아이템에 넘긴다.
/// 높이는 메뉴바와 같다. 배경 모양과 불투명도는 TrayBackgroundView가 디자인 설정대로 그린다.
/// 라이트/다크는 앱 테마(NSApp.appearance)를 따르고, 노치 디자인만 늘 어둡게 그린다.
final class TrayBarView: NSView {
    /// 메뉴바 높이. 컨트롤러가 화면에 맞춰 정한다.
    var height: CGFloat = 24

    var onHide: (() -> Void)?
    var onMore: ((NSView) -> Void)?
    var onMenuSelect: ((_ slotID: UUID, _ itemID: String, _ menuID: String) -> Void)?
    var onItemClick: (
        (_ slotID: UUID, _ itemID: String, _ anchor: NSRect, _ button: String, _ modifiers: [String]) -> Void
    )?
    var onDrop: ((_ slotID: UUID, _ itemID: String, _ paths: [String]) -> Void)?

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
        registerForDraggedTypes([TraySlotView.dragType, .fileURL])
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
            let view = TraySlotView(slot: slot, height: buttonHeight)
            view.onMenuSelect = { [weak self] in self?.onMenuSelect?(slot.id, $0, $1) }
            view.onItemClick = { [weak self] in self?.onItemClick?(slot.id, $0, $1, $2, $3) }
            stack.addArrangedSubview(view)
        }
        stack.addArrangedSubview(moreButton())
    }

    /// custom 아이템 칸의 자리 (이 뷰 좌표). 그 아이템이 줄에 그려져 있지 않으면 nil.
    func customSpot(slotID: UUID, itemID: String) -> NSRect? {
        guard let slotView = slotViews.first(where: { $0.slot.id == slotID }) else { return nil }
        let view = slotView.arrangedSubviews
            .compactMap { $0 as? TrayItemView }
            .first { $0.item.id == itemID && $0.item.customWidth != nil }
        return view.map { $0.convert($0.bounds, to: self) }
    }

    /// 허용 말풍선을 붙일 앱 자리
    func slotView(for slotID: UUID) -> NSView? {
        slotViews.first { $0.slot.id == slotID }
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

    // MARK: 끌어 놓기

    private var slotViews: [TraySlotView] {
        stack.arrangedSubviews.compactMap { $0 as? TraySlotView }
    }

    private static func contains(_ view: NSView, _ info: NSDraggingInfo) -> Bool {
        view.bounds.contains(view.convert(info.draggingLocation, from: nil))
    }

    /// 파일을 놓을 수 있는 아이템 (acceptsDrop)
    private func dropTarget(_ info: NSDraggingInfo) -> (slot: TraySlotView, item: TrayItemView)? {
        for slotView in slotViews {
            let items = slotView.arrangedSubviews.compactMap { $0 as? TrayItemView }
            if let item = items.first(where: { $0.item.acceptsDrop && Self.contains($0, info) }) {
                return (slotView, item)
            }
        }
        return nil
    }

    private func operation(for info: NSDraggingInfo) -> NSDragOperation {
        if info.draggingPasteboard.availableType(from: [TraySlotView.dragType]) != nil {
            return slotViews.contains { Self.contains($0, info) } ? .move : []
        }
        return dropTarget(info) == nil ? [] : .copy
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        operation(for: sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        operation(for: sender)
    }

    /// 앱 자리: 놓은 자리의 왼쪽 반이면 그 앞, 오른쪽 반이면 그 뒤로. 파일: 그 아이템의 앱에 drop.
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let pasteboard = sender.draggingPasteboard
        if let key = pasteboard.string(forType: TraySlotView.dragType) {
            guard let target = slotViews.first(where: { Self.contains($0, sender) }), target.slot.key != key else {
                return false
            }
            let after = target.convert(sender.draggingLocation, from: nil).x > target.bounds.midX
            SlotPreferences.move(key, to: target.slot.key, after: after, shown: slotViews.map(\.slot.key))
            return true
        }
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
        guard let target = dropTarget(sender), let urls, !urls.isEmpty else { return false }
        onDrop?(target.slot.slot.id, target.item.item.id, urls.map(\.path))
        return true
    }
}
