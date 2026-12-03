import AppKit

/// OpenMenuBar 아이템 아래에 앱의 팝오버를 띄운다.
/// 바깥을 누르거나 Esc를 누르면 닫히고, 아이템을 다시 누르면 토글된다.
@MainActor
final class OpenMenuBarPopover {
    /// 바깥 클릭으로 닫힌 직후 같은 클릭이 아이템 클릭으로 다시 들어와 곧바로 열리는 것을 막는다.
    static let reopenGuard: TimeInterval = 0.3
    static let gap: CGFloat = 6
    static let screenMargin: CGFloat = 8
    static let escapeKeyCode: UInt16 = 53

    private var panel: OpenMenuBarPopoverPanel?
    private var monitors: [Any] = []
    private var resignObserver: NSObjectProtocol?
    private var lastClosed = Date.distantPast

    func toggle(below anchor: CGRect, makeContent: () -> NSView) {
        if panel != nil {
            close()
            return
        }
        guard Date().timeIntervalSince(lastClosed) > Self.reopenGuard else { return }
        show(makeContent(), below: anchor)
    }

    func close() {
        panel?.close()
    }

    private func show(_ content: NSView, below anchor: CGRect) {
        let panel = OpenMenuBarPopoverPanel(content: content)
        panel.setFrame(frame(for: content.fittingSize, below: anchor), display: true)
        panel.onClose = { [weak self] in self?.didClose() }
        // MenuBarExtra처럼 앱을 활성화해야 팝오버가 키 창이 되어 Esc와 keyWindow.close()가 듣는다.
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel

        let outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        let escape = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == Self.escapeKeyCode else { return event }
            MainActor.assumeIsolated { self?.close() }
            return nil
        }
        monitors = [outside, escape].compactMap { $0 }
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    /// 아이템 왼쪽 끝에 맞춰 바로 아래. 화면 밖으로 나가면 안쪽으로 민다.
    private func frame(for size: CGSize, below anchor: CGRect) -> CGRect {
        let screen = NSScreen.screens.first { $0.frame.intersects(anchor) } ?? NSScreen.main
        let bounds = screen?.frame ?? anchor
        let maxX = bounds.maxX - size.width - Self.screenMargin
        let x = max(bounds.minX + Self.screenMargin, min(anchor.minX, maxX))
        return CGRect(x: x, y: anchor.minY - size.height - Self.gap, width: size.width, height: size.height)
    }

    private func didClose() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        if let resignObserver {
            NotificationCenter.default.removeObserver(resignObserver)
        }
        resignObserver = nil
        panel = nil
        lastClosed = Date()
    }
}
