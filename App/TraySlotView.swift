import AppKit

/// 앱 하나의 자리: 아이템은 앞의 2개만 그리고 나머지는 "+N"으로 접는다 (PROTOCOL.md 8).
/// 아이템들은 합쳐서 180pt를 넘지 않고, 넘치면 글자가 말줄임으로 줄어든다.
/// 두 한도는 설정에서 앱마다 바꾸거나 없앨 수 있다 (SlotPreferences). custom 아이템은 요청한 너비를 쓰되,
/// 사용자가 너비를 정했으면 그 안으로 줄인다.
/// 클릭하면 menu(또는 click 이벤트), 오른쪽 클릭하면 altMenu와 호스트 항목(또는 click 이벤트, button "right").
/// 아이템을 누른 채 끌면 이 자리 전체를 끌어 순서를 바꾼다. 놓는 곳은 TrayBarView가 받는다.
final class TraySlotView: NSStackView, NSDraggingSource {
    static let dragType = NSPasteboard.PasteboardType("com.kolee.openmenubar.slot")

    let slot: AppSlot
    var onMenuSelect: ((_ itemID: String, _ menuID: String) -> Void)?
    var onItemClick: ((_ itemID: String, _ anchor: NSRect, _ button: String, _ modifiers: [String]) -> Void)?

    init(slot: AppSlot, height: CGFloat) {
        self.slot = slot
        super.init(frame: .zero)
        orientation = .horizontal
        spacing = 0
        if let peer = slot.pendingPeer {
            addArrangedSubview(Self.pendingButton(peer, height: height))
            return
        }
        let userWidth = SlotPreferences.width(for: slot.key)
        let maxWidth: CGFloat? = userWidth == SlotPreferences.noLimit ? nil
            : userWidth.map(CGFloat.init) ?? SlotPreferences.defaultWidth
        let views = slot.items.prefix(Self.shownCount(slot)).map { item in
            let view = TrayItemView(item: item, height: height)
            view.toolTip = item.tooltip.map { slot.isUnsigned ? "\($0)\n\(slot.shownName)" : $0 } ?? slot.shownName
            view.onClick = { [weak self] view, event, button in self?.clicked(view, event: event, button: button) }
            view.onDragStart = { [weak self] event in self?.startDrag(event) }
            if let custom = item.customWidth, let userWidth, userWidth != SlotPreferences.noLimit {
                view.widthAnchor.constraint(equalToConstant: min(custom, CGFloat(userWidth))).isActive = true
            }
            addArrangedSubview(view)
            return view
        }
        if let maxWidth {
            Self.fit(views.filter { $0.item.customWidth == nil }, maxWidth: maxWidth)
        }
        let rest = slot.items.count - views.count
        if rest > 0 {
            let more = TrayButton(image: nil, title: "+\(rest)", height: height)
            more.contentTintColor = .secondaryLabelColor
            more.toolTip = slot.shownName
            more.onClick = { [weak self] button in self?.showRest(below: button) }
            addArrangedSubview(more)
        }
    }

    /// 허용을 기다리는 자리: 흐린 앱 아이콘 오른쪽 위에 주황 점. 말풍선이 열려 있는 동안 눌린 모양으로 둔다.
    private static func pendingButton(_ peer: PeerIdentity, height: CGFloat) -> TrayButton {
        let appIcon = peer.icon
        let size = NSSize(width: 16, height: 16)
        let image = NSImage(size: size, flipped: false) { rect in
            appIcon.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 0.5)
            NSColor.systemOrange.setFill()
            NSBezierPath(ovalIn: NSRect(x: rect.maxX - 6, y: rect.maxY - 6, width: 6, height: 6)).fill()
            return true
        }
        let button = TrayButton(image: image, title: nil, height: height)
        button.isPressed = true
        button.toolTip = String(localized: "Waiting for your answer")
        button.setAccessibilityLabel(peer.name)
        return button
    }

    /// 아이템들이 합쳐 180pt를 넘으면 글자만 줄인다 (아이콘과 표시는 그대로).
    /// 남는 자리를 글자들에 고르게 나누되, 짧은 글자는 자기 길이만 쓰고 남은 몫을 긴 글자에 넘긴다.
    private static func shownCount(_ slot: AppSlot) -> Int {
        let items = SlotPreferences.items(for: slot.key) ?? SlotPreferences.defaultItems
        return items == SlotPreferences.noLimit ? slot.items.count : items
    }

    private static func fit(_ views: [TrayItemView], maxWidth: CGFloat) {
        let natural = views.map(\.intrinsicContentSize.width)
        guard natural.reduce(0, +) > maxWidth else { return }
        let titles = zip(natural, views).map { max($0 - $1.fixedWidth, 0) }
        var remaining = max(maxWidth - zip(natural, titles).map(-).reduce(0, +), 0)
        var given = titles
        for (done, index) in titles.indices.sorted(by: { titles[$0] < titles[$1] }).enumerated() {
            given[index] = min(titles[index], remaining / CGFloat(titles.count - done))
            remaining -= given[index]
        }
        for (index, view) in views.enumerated() {
            let width = (natural[index] - titles[index] + given[index]).rounded(.down)
            view.widthAnchor.constraint(equalToConstant: width).isActive = true
        }
    }

    required init?(coder: NSCoder) {
        nil
    }

    /// 왼쪽: action이 "event"면 click, 아니면 menu. 오른쪽: altMenu가 있으면 그것과 호스트 항목, 없으면 click.
    private func clicked(_ view: TrayItemView, event: NSEvent, button: String) {
        let item = view.item
        let isRight = button == "right"
        if isRight ? item.altMenu.isEmpty : item.sendsClick {
            onItemClick?(item.id, Self.anchor(of: view), button, ClickModifiers.names(of: event.modifierFlags))
            return
        }
        let menu = isRight ? item.altMenu : item.menu
        guard !menu.isEmpty else { return }
        let builder = MenuBuilder { [weak self] menuID in self?.onMenuSelect?(item.id, menuID) }
        let built = builder.menu(menu)
        if isRight {
            built.addItem(.separator())
            let slot = slot
            built.addItem(builder.action(String(localized: "Hide \(slot.name)")) { SlotPreferences.hide(slot) })
        }
        view.isPressed = true
        withExtendedLifetime(builder) { Self.popUp(built, below: view) }
        view.isPressed = false
    }

    /// "+N": 접힌 아이템들. 메뉴가 있는 것은 하위 메뉴로, click 이벤트를 쓰는 것은 고르면 click을 보낸다.
    private func showRest(below button: TrayButton) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        var builders: [MenuBuilder] = []
        for item in slot.items.dropFirst(Self.shownCount(slot)) {
            let builder = MenuBuilder { [weak self] menuID in self?.onMenuSelect?(item.id, menuID) }
            builders.append(builder)
            let title = item.shownTitle ?? item.tooltip ?? item.id
            let entry = builder.action(title) { [weak self, weak button] in
                guard let button else { return }
                self?.onItemClick?(item.id, Self.anchor(of: button), "left", [])
            }
            if !item.sendsClick {
                entry.action = nil
                entry.submenu = item.menu.isEmpty ? nil : builder.menu(item.menu)
                entry.isEnabled = !item.menu.isEmpty
            }
            entry.image = item.image
            entry.toolTip = item.tooltip
            menu.addItem(entry)
        }
        button.isPressed = true
        withExtendedLifetime(builders) { Self.popUp(menu, below: button) }
        button.isPressed = false
    }

    private static func popUp(_ menu: NSMenu, below view: NSView) {
        let point = NSPoint(x: 0, y: view.isFlipped ? view.bounds.maxY + 5 : -5)
        menu.popUp(positioning: nil, at: point, in: view)
    }

    /// 화면 좌표 (AppKit 전역 좌표, 포인트)
    private static func anchor(of view: NSView) -> NSRect {
        view.window?.convertToScreen(view.convert(view.bounds, to: nil)) ?? .zero
    }

    // MARK: 끌어서 순서 바꾸기

    private func startDrag(_ mouseDown: NSEvent) {
        let pasteboardItem = NSPasteboardItem()
        pasteboardItem.setString(slot.key, forType: Self.dragType)
        let dragItem = NSDraggingItem(pasteboardWriter: pasteboardItem)
        dragItem.setDraggingFrame(bounds, contents: snapshot())
        beginDraggingSession(with: [dragItem], event: mouseDown, source: self)
    }

    private func snapshot() -> NSImage? {
        guard let rep = bitmapImageRepForCachingDisplay(in: bounds) else { return nil }
        cacheDisplay(in: bounds, to: rep)
        let image = NSImage(size: bounds.size)
        image.addRepresentation(rep)
        return image
    }

    func draggingSession(
        _ session: NSDraggingSession,
        sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        context == .withinApplication ? .move : []
    }
}
