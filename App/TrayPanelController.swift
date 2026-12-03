import AppKit

/// 메뉴바 바로 아래 오른쪽 끝 패널.
/// ⌃로 올리면 숨었다가 설정한 시간 뒤 내려오고, 숨어 있을 때 메뉴바에 hoverDwell 동안 머물면 바로 내려온다.
/// fullScreenAuxiliary를 주지 않아서 전체화면 Space에서는 보이지 않는다.
final class TrayPanelController {
    static let hoverDwell: TimeInterval = 0.4

    private let panel: NSPanel
    private let bar = TrayBarView()
    private let store: TrayStore
    private let hostMenu = HostMenu()
    private var hiddenUntil: Date?
    private var hoverStart: Date?
    private var timer: Timer?

    init(store: TrayStore) {
        self.store = store
        panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue - 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        // 배경이 반투명이라 기본값이면 클릭이 아래 창으로 빠진다. false로 명시하면 전부 받는다.
        panel.ignoresMouseEvents = false
        panel.hidesOnDeactivate = false
        panel.contentView = bar

        bar.onHide = { [weak self] in self?.hide() }
        hostMenu.onHide = { [weak self] in self?.hide() }
        bar.onMore = { [weak self] button in self?.showHostMenu(below: button) }
        bar.onMenuSelect = { store.onMenuSelect?($0, $1, $2) }
        bar.onItemClick = { store.onItemClick?($0, $1, $2) }
        store.onChange = { [weak self] in self?.refresh() }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in self?.refresh() }
        refresh()
    }

    private func refresh() {
        if let screen = NSScreen.screens.first {
            bar.height = Self.menuBarHeight(of: screen)
        }
        bar.render(store.slots)
        guard let frame = shownFrame() else {
            panel.orderOut(nil)
            return
        }
        guard hiddenUntil == nil else { return }
        panel.setFrame(frame, display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()
    }

    /// 메뉴바 높이. 노치 있는 화면은 더 높다. 메뉴바 자동 숨김이면 시스템 기본값.
    private static func menuBarHeight(of screen: NSScreen) -> CGFloat {
        let height = screen.frame.maxY - screen.visibleFrame.maxY
        return height > 0 ? height : NSStatusBar.system.thickness
    }

    /// 메뉴바가 있는 화면의 오른쪽 끝, 메뉴바 바로 아래에 붙인다.
    private func shownFrame() -> NSRect? {
        guard let screen = NSScreen.screens.first else { return nil }
        return NSRect(
            x: screen.frame.maxX - bar.preferredWidth,
            y: screen.visibleFrame.maxY - bar.height,
            width: bar.preferredWidth,
            height: bar.height
        )
    }

    private func showHostMenu(below button: NSView) {
        let point = NSPoint(x: 0, y: button.isFlipped ? button.bounds.maxY + 5 : -5)
        (button as? TrayButton)?.isPressed = true
        hostMenu.menu().popUp(positioning: nil, at: point, in: button)
        (button as? TrayButton)?.isPressed = false
    }

    private func hide() {
        guard let frame = shownFrame() else { return }
        hiddenUntil = Date().addingTimeInterval(TraySettings.returnDelay)
        animate(to: frame.offsetBy(dx: 0, dy: frame.height), alpha: 0)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.tick() }
    }

    private func show() {
        hiddenUntil = nil
        hoverStart = nil
        timer?.invalidate()
        timer = nil
        guard let frame = shownFrame() else { return }
        animate(to: frame, alpha: 1)
    }

    private func animate(to frame: NSRect, alpha: CGFloat) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            panel.animator().setFrame(frame, display: true)
            panel.animator().alphaValue = alpha
        }
    }

    private func tick() {
        guard let until = hiddenUntil, let screen = NSScreen.screens.first else { return }
        if Date() >= until {
            show()
            return
        }
        let mouse = NSEvent.mouseLocation
        let inMenuBar = TraySettings.hoverToReturn
            && mouse.y >= screen.visibleFrame.maxY && mouse.y <= screen.frame.maxY
            && mouse.x >= screen.frame.minX && mouse.x <= screen.frame.maxX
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
