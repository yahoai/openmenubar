import AppKit

/// 메뉴바 바로 아래에 붙는 줄 패널. 설정에 따라 마우스가 있는 모니터 하나, 또는 모든 모니터에 하나씩 띄운다.
/// ⌃로 올리면 숨었다가 설정한 시간 뒤 내려오고, 숨어 있을 때 메뉴바에 hoverDwell 동안 머물면 바로 내려온다.
/// fullScreenAuxiliary를 주지 않아서 전체화면 Space에서는 보이지 않는다.
final class TrayPanelController {
    static let hoverDwell: TimeInterval = 0.4

    /// 모니터 하나에 붙은 줄
    private final class Row {
        let panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        let bar = TrayBarView()

        init() {
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue - 1)
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
            // 배경이 반투명이라 기본값이면 클릭이 아래 창으로 빠진다. false로 명시하면 전부 받는다.
            panel.ignoresMouseEvents = false
            panel.hidesOnDeactivate = false
            panel.contentView = bar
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

    init(store: TrayStore) {
        self.store = store
        hostMenu.onHide = { [weak self] in self?.hide() }
        store.onChange = { [weak self] in self?.refresh() }
        // 화면이 바뀌거나 설정 창에서 값을 바꾸면 다시 붙인다
        for name in [NSApplication.didChangeScreenParametersNotification, UserDefaults.didChangeNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.refresh()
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
            rows.removeLast().panel.orderOut(nil)
        }
        shownScreens = screens.map(\.frame)
        for (row, screen) in zip(rows, screens) {
            row.bar.height = Self.menuBarHeight(of: screen)
            row.bar.applyLook(
                style: TraySettings.barStyle,
                position: TraySettings.position,
                opacity: TraySettings.barOpacity
            )
            row.bar.render(store.slots)
            guard hiddenUntil == nil else { continue }
            let frame = Self.shownFrame(of: row.bar, on: screen)
            row.panel.orderFrontRegardless()
            if animated {
                animate(row.panel, to: frame, alpha: 1)
            } else {
                row.panel.setFrame(frame, display: true)
                row.panel.alphaValue = 1
            }
        }
    }

    private func makeRow() -> Row {
        let row = Row()
        let store = store
        row.bar.onHide = { [weak self] in self?.hide() }
        row.bar.onMore = { [weak self] button in self?.showHostMenu(below: button) }
        row.bar.onMenuSelect = { store.onMenuSelect?($0, $1, $2) }
        row.bar.onItemClick = { store.onItemClick?($0, $1, $2) }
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
        for row in rows {
            switch TraySettings.hideStyle {
            case .instant:
                row.panel.orderOut(nil)
            case .fadeUp:
                let frame = row.panel.frame
                animate(row.panel, to: frame.offsetBy(dx: 0, dy: frame.height + TraySettings.barStyle.gap), alpha: 0)
            }
        }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.tick() }
    }

    /// 숨긴 뒤 방식을 바꿨어도 나오도록 layout이 먼저 앞에 둔다 (바로 숨기기는 창을 내려 둔다)
    private func show() {
        hiddenUntil = nil
        hoverStart = nil
        timer?.invalidate()
        timer = nil
        layout(animated: TraySettings.hideStyle == .fadeUp)
    }

    private func animate(_ panel: NSPanel, to frame: NSRect, alpha: CGFloat) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            panel.animator().setFrame(frame, display: true)
            panel.animator().alphaValue = alpha
        }
    }

    /// 숨어 있는 동안: 시간이 다 되거나, 마우스가 어느 모니터든 메뉴바에 hoverDwell 동안 머물면 내려온다.
    private func tick() {
        guard let until = hiddenUntil else { return }
        if Date() >= until {
            show()
            return
        }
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
