import AppKit

/// 메뉴바 바로 아래에 붙는 줄 패널. 설정에 따라 마우스가 있는 모니터 하나, 또는 모든 모니터에 하나씩 띄운다.
/// ⌃로 올리면 숨었다가 설정한 시간 뒤 내려오고, 숨어 있을 때 메뉴바에 hoverDwell 동안 머물면 바로 내려온다.
/// 숨어 있는 동안은 메뉴바 바로 아래에 다시 내려오기까지 남은 시간을 가는 선(줄 너비에서 줄어듦)으로 보여 준다.
/// 전체화면 앱이 덮은 모니터에서는 줄과 선을 내린다 (FullScreenWindows). Space나 앱이 바뀔 때마다 다시 판단한다.
final class TrayPanelController {
    static let hoverDwell: TimeInterval = 0.4
    static let lineHeight: CGFloat = 2
    static let animationDuration: TimeInterval = 0.25

    /// 모니터 하나에 붙은 줄
    private final class Row {
        let panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        let bar = TrayBarView()
        /// 숨김 중 남은 시간 선. 클릭은 그대로 아래로 보낸다.
        let line = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        /// 나와 있을 때의 자리. 숨어 있어도 선 위치를 잡으려고 늘 갱신한다.
        var shownFrame = NSRect.zero
        /// 이 모니터를 전체화면 앱이 덮고 있다
        var isCovered = false

        init() {
            // 알림 센터 창(21)보다 아래여야 알림 센터가 줄을 덮는다. custom 아이템 창은 줄 + 1이라 19.
            panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.utilityWindow)))
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
            // 배경이 반투명이라 기본값이면 클릭이 아래 창으로 빠진다. false로 명시하면 전부 받는다.
            panel.ignoresMouseEvents = false
            panel.hidesOnDeactivate = false
            panel.contentView = bar
            line.level = panel.level
            line.collectionBehavior = panel.collectionBehavior
            line.backgroundColor = .controlAccentColor
            line.hasShadow = false
            line.ignoresMouseEvents = true
            line.hidesOnDeactivate = false
        }

        func orderOut() {
            panel.orderOut(nil)
            line.orderOut(nil)
        }
    }

    private let store: TrayStore
    private let hostMenu = HostMenu()
    private var rows: [Row] = []
    /// 지금 줄이 붙은 모니터들. 마우스가 다른 모니터로 가면 비교해서 옮긴다.
    private var shownScreens: [NSRect] = []
    private var hiddenUntil: Date?
    private var hoverStart: Date?
    private var timer: Timer?
    private var monitors: [Any] = []
    private let allowPopover = AllowPopover()
    private let customFrames = CustomFrames()
    /// 이미 말풍선을 보여 준 대기 자리. 사용자가 그 뒤에 줄을 숨기면 숨긴 동안은 다시 끌어내리지 않는다.
    private var presentedPending: Set<UUID> = []

    init(store: TrayStore) {
        self.store = store
        hostMenu.onHide = { [weak self] in self?.hide() }
        store.onChange = { [weak self] in self?.refresh() }
        customFrames.send = { [weak store] in store?.onFrame?($0, $1) }
        // 시스템 라이트/다크가 바뀌면 custom 아이템에 새 모양을 알린다. 모양은 알림 뒤에 바뀐다.
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.async { self?.refresh() }
        }
        // 화면이 바뀌거나 설정 창에서 값을 바꾸면 다시 붙인다.
        // 비동기로: UserDefaults 알림은 글자 엔진 초기화(registerDefaults)처럼 SwiftUI 레이아웃 도중에도
        // 동기로 오는데, 그 자리에서 줄을 다시 배치하면 SwiftUI 갱신에 다시 들어가 죽는다.
        for name in [NSApplication.didChangeScreenParametersNotification, UserDefaults.didChangeNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                DispatchQueue.main.async { self?.refresh() }
            }
        }
        // 전체화면에 들어가고 나올 때. Space 전환 애니메이션이 끝난 뒤 창 크기가 잡히므로 조금 뒤에 한 번 더 본다.
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.refresh()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self?.refresh() }
            }
        }
        // 마우스 따라가기: 다른 앱 위(전역)와 우리 창 위(로컬) 둘 다 본다
        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: moves, handler: { [weak self] _ in
            self?.followPointer()
        }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: moves, handler: { [weak self] event in
            self?.followPointer()
            return event
        }) {
            monitors.append(local)
        }
        refresh()
    }

    private var targetScreens: [NSScreen] {
        switch TraySettings.displays {
        case .all: NSScreen.screens
        case .pointer: [Self.screen(at: NSEvent.mouseLocation) ?? NSScreen.screens.first].compactMap { $0 }
        }
    }

    private static func screen(at point: NSPoint) -> NSScreen? {
        NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) }
    }

    private func followPointer() {
        guard TraySettings.displays == .pointer,
              let screen = Self.screen(at: NSEvent.mouseLocation),
              shownScreens != [screen.frame] else { return }
        refresh()
    }

    private func refresh() {
        layout(animated: false)
    }

    /// 대상 모니터마다 줄을 하나씩 맞추고 그린다. 숨어 있으면 내용만 바꾸고 자리는 그대로 둔다.
    private func layout(animated: Bool) {
        let screens = targetScreens
        while rows.count < screens.count {
            rows.append(makeRow())
        }
        while rows.count > screens.count {
            rows.removeLast().orderOut()
        }
        shownScreens = screens.map(\.frame)
        let covered = FullScreenWindows.coveredScreenFrames()
        for (row, screen) in zip(rows, screens) {
            row.bar.height = Self.menuBarHeight(of: screen)
            row.bar.applyLook(
                style: TraySettings.barStyle,
                position: TraySettings.position,
                opacity: TraySettings.barOpacity
            )
            row.bar.render(SlotPreferences.visible(store.slots))
            let frame = Self.shownFrame(of: row.bar, on: screen)
            row.shownFrame = frame
            // custom 칸 위치를 재려면 움직여 갈 크기로 미리 배치해 둔다
            row.bar.setFrameSize(frame.size)
            row.bar.layoutSubtreeIfNeeded()
            row.isCovered = covered.contains(screen.frame)
            if row.isCovered {
                row.orderOut()
                continue
            }
            guard hiddenUntil == nil else { continue }
            row.panel.orderFrontRegardless()
            if animated {
                animate(row.panel, to: frame, alpha: 1)
            } else {
                row.panel.setFrame(frame, display: true)
                row.panel.alphaValue = 1
            }
        }
        sendFrames(duration: animated ? Self.animationDuration : 0)
        // 줄 크기와 자리가 다 잡힌 뒤에 붙여야 말풍선이 제자리에 나온다
        DispatchQueue.main.async { [weak self] in self?.updateAllowPopover() }
    }

    /// 허용을 기다리는 앱이 있으면 그 자리에서 말풍선을 연다. 처음 온 앱이면 숨어 있던 줄을 내린다.
    /// 모니터가 여러 대면 마우스가 있는 모니터의 줄에 붙인다.
    private func updateAllowPopover() {
        presentedPending.formIntersection(store.slots.map(\.id))
        guard let slot = store.slots.first(where: { $0.pendingPeer != nil }), let peer = slot.pendingPeer else {
            allowPopover.close()
            return
        }
        if hiddenUntil != nil {
            presentedPending.contains(slot.id) ? allowPopover.close() : show()
            return
        }
        presentedPending.insert(slot.id)
        let screen = Self.screen(at: NSEvent.mouseLocation)?.frame
        let row = rows.first { screen?.intersects($0.shownFrame) == true } ?? rows.first
        guard let view = row?.bar.slotView(for: slot.id), view.window?.isVisible == true else {
            allowPopover.close()
            return
        }
        allowPopover.show(slot.id, peer: peer, below: view)
    }

    private func makeRow() -> Row {
        let row = Row()
        let store = store
        row.bar.onHide = { [weak self] in self?.hide() }
        row.bar.onMore = { [weak self] button in self?.showHostMenu(below: button) }
        row.bar.onMenuSelect = { store.onMenuSelect?($0, $1, $2) }
        row.bar.onItemClick = { store.onItemClick?($0, $1, $2, $3, $4) }
        row.bar.onDrop = { store.onDrop?($0, $1, $2) }
        return row
    }

    /// 메뉴바 높이. 노치 있는 화면은 더 높다. 메뉴바 자동 숨김이면 시스템 기본값.
    private static func menuBarHeight(of screen: NSScreen) -> CGFloat {
        let height = screen.frame.maxY - screen.visibleFrame.maxY
        return height > 0 ? height : NSStatusBar.system.thickness
    }

    /// 그 모니터의 메뉴바 바로 아래, 설정한 위치(왼쪽, 가운데, 오른쪽)에 붙인다.
    /// 캡슐과 유리는 메뉴바와 화면 끝에서 gap만큼 띄운다.
    private static func shownFrame(of bar: TrayBarView, on screen: NSScreen) -> NSRect {
        let width = bar.preferredWidth
        let gap = TraySettings.barStyle.gap
        let x = switch TraySettings.position {
        case .left: screen.frame.minX + gap
        case .center: screen.frame.midX - width / 2
        case .right: screen.frame.maxX - width - gap
        }
        return NSRect(x: x, y: screen.visibleFrame.maxY - bar.height - gap, width: width, height: bar.height)
    }

    private func showHostMenu(below button: NSView) {
        let point = NSPoint(x: 0, y: button.isFlipped ? button.bounds.maxY + 5 : -5)
        (button as? TrayButton)?.isPressed = true
        hostMenu.menu().popUp(positioning: nil, at: point, in: button)
        (button as? TrayButton)?.isPressed = false
    }

    private func hide() {
        hiddenUntil = Date().addingTimeInterval(TraySettings.returnDelay)
        allowPopover.close()
        sendFrames(duration: TraySettings.hideStyle == .fadeUp ? Self.animationDuration : 0)
        for row in rows {
            switch TraySettings.hideStyle {
            case .instant:
                row.panel.orderOut(nil)
            case .fadeUp:
                let frame = row.panel.frame
                let up = frame.offsetBy(dx: 0, dy: frame.height + TraySettings.barStyle.gap)
                // 투명해져도 창이 남아 있으면 그 자리 클릭을 가로챈다. 다 사라지면 내린다 (그 사이 다시 나왔으면 두고).
                animate(row.panel, to: up, alpha: 0) { [weak self, weak row] in
                    guard self?.hiddenUntil != nil else { return }
                    row?.panel.orderOut(nil)
                }
            }
        }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.tick() }
        updateLines()
    }

    /// 숨긴 뒤 방식을 바꿨어도 나오도록 layout이 먼저 앞에 둔다 (바로 숨기기는 창을 내려 둔다)
    private func show() {
        hiddenUntil = nil
        hoverStart = nil
        timer?.invalidate()
        timer = nil
        rows.forEach { $0.line.orderOut(nil) }
        layout(animated: TraySettings.hideStyle == .fadeUp)
    }

    /// custom 아이템 앱에 보낸 frame과 같은 때, 같은 곡선으로 움직인다 (CustomFrames.lead 뒤에 출발).
    private func animate(_ panel: NSPanel, to frame: NSRect, alpha: CGFloat, completion: (() -> Void)? = nil) {
        DispatchQueue.main.asyncAfter(deadline: .now() + CustomFrames.lead) {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = Self.animationDuration
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(frame, display: true)
                panel.animator().alphaValue = alpha
            }, completionHandler: completion)
        }
    }

    /// custom 아이템을 가진 앱들에 칸 위치를 알린다. 숨어 있으면 alpha 0이고,
    /// 위로 사라지는 방식이면 올라간 자리로 보낸다. 전체화면 앱이 덮은 줄은 뺀다.
    private func sendFrames(duration: TimeInterval) {
        let hidden = hiddenUntil != nil
        let rise = hidden && TraySettings.hideStyle == .fadeUp
        let states = rows.filter { !$0.isCovered }.map { row in
            CustomFrames.Row(
                bar: row.bar,
                frame: row.shownFrame.offsetBy(dx: 0, dy: rise ? row.shownFrame.height + TraySettings.barStyle.gap : 0),
                alpha: hidden ? 0 : 1,
                level: row.panel.level.rawValue
            )
        }
        customFrames.update(rows: states, slots: store.slots, duration: duration)
    }

    /// 남은 시간 선: 줄이 있던 자리 바로 위(메뉴바 바로 아래)에서, 줄의 붙은 쪽을 기준으로 줄어든다.
    private func updateLines() {
        guard let until = hiddenUntil else { return }
        let fraction = min(max(until.timeIntervalSinceNow / TraySettings.returnDelay, 0), 1)
        for row in rows where !row.isCovered {
            let full = row.shownFrame
            let width = max((full.width * fraction).rounded(), 1)
            let x = switch TraySettings.position {
            case .left: full.minX
            case .center: full.midX - width / 2
            case .right: full.maxX - width
            }
            let y = full.maxY + TraySettings.barStyle.gap - Self.lineHeight
            row.line.setFrame(NSRect(x: x, y: y, width: width, height: Self.lineHeight), display: true)
            row.line.orderFrontRegardless()
        }
    }

    /// 숨어 있는 동안: 시간이 다 되거나, 마우스가 어느 모니터든 메뉴바에 hoverDwell 동안 머물면 내려온다.
    private func tick() {
        guard let until = hiddenUntil else { return }
        if Date() >= until {
            show()
            return
        }
        updateLines()
        let mouse = NSEvent.mouseLocation
        let inMenuBar = TraySettings.hoverToReturn
            && Self.screen(at: mouse).map { mouse.y >= $0.visibleFrame.maxY } == true
        guard inMenuBar else {
            hoverStart = nil
            return
        }
        let start = hoverStart ?? Date()
        hoverStart = start
        if Date().timeIntervalSince(start) >= Self.hoverDwell {
            show()
        }
    }
}
