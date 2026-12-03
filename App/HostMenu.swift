import AppKit

/// 줄 끝 … 버튼의 메뉴: 잠시 올리기, 설정, 업데이트 확인, 정보, 종료.
/// 메뉴바를 비워 두려고 OpenMenuBar는 자기 아이콘을 메뉴바에 두지 않는다.
final class HostMenu: NSObject {
    var onHide: (() -> Void)?

    func menu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(.sectionHeader(title: "OpenMenuBar"))
        menu.addItem(item(String(localized: "Hide for a While"), #selector(hide)))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Settings…"), #selector(settings), key: ","))
        menu.addItem(item(String(localized: "Check for Updates…"), #selector(checkForUpdates)))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "About OpenMenuBar"), #selector(about)))
        menu.addItem(item(String(localized: "Quit OpenMenuBar"), #selector(quit)))
        return menu
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func hide() {
        onHide?()
    }

    @objc private func settings() {
        SettingsWindow.shared.show()
    }

    @objc private func checkForUpdates() {
        UpdateChecker.shared.check(userInitiated: true)
    }

    @objc private func about() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(nil)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
