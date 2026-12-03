import AppKit
import SwiftUI

/// 설정 창 하나를 만들어 두고 다시 연다. 메뉴바 앱(LSUIElement)이라 열 때 앞으로 끌어온다.
/// 열 때마다 마우스가 있는 모니터 한가운데로 옮긴다. macOS 설정 창처럼 위쪽 도구막대 탭(일반, 줄, 앱)으로 나눈다.
final class SettingsWindow {
    static let shared = SettingsWindow()

    private var window: NSWindow?

    func show() {
        let window = window ?? makeWindow()
        self.window = window
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main {
            let area = screen.visibleFrame
            let size = window.frame.size
            window.setFrameOrigin(NSPoint(x: area.midX - size.width / 2, y: area.midY - size.height / 2))
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let tabs = NSTabViewController()
        tabs.tabStyle = .toolbar
        tabs.addTabViewItem(Self.tab(GeneralSettingsView(), label: String(localized: "General"), symbol: "gearshape"))
        tabs.addTabViewItem(Self.tab(BarSettingsView(), label: String(localized: "Bar"), symbol: "menubar.rectangle"))
        tabs.addTabViewItem(Self.tab(AppsSettingsView(), label: String(localized: "Apps"), symbol: "square.grid.2x2"))
        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        return window
    }

    /// 탭마다 자기 내용 크기를 알려서, 탭을 바꾸면 창 높이가 그 탭에 맞춰진다.
    private static func tab(_ view: some View, label: String, symbol: String) -> NSTabViewItem {
        let controller = NSHostingController(rootView: view)
        controller.sizingOptions = .preferredContentSize
        controller.title = label
        let item = NSTabViewItem(viewController: controller)
        item.label = label
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        return item
    }
}
