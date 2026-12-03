import AppKit
import ServiceManagement

/// 줄 오른쪽 끝 … 버튼의 메뉴: OpenMenuBar 자체 설정, 정보, 종료.
/// 메뉴바를 비워 두려고 OpenMenuBar는 자기 아이콘을 메뉴바에 두지 않는다.
final class HostMenu: NSObject {
    var onHide: (() -> Void)?

    func menu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(.sectionHeader(title: "OpenMenuBar"))
        menu.addItem(item("위로 올리기", #selector(hide)))
        menu.addItem(.separator())
        menu.addItem(returnDelayItem())

        let hover = item("메뉴바에 마우스를 올리면 바로 내려오기", #selector(toggleHover))
        hover.state = TraySettings.hoverToReturn ? .on : .off
        menu.addItem(hover)

        let login = item("로그인 시 실행", #selector(toggleLaunchAtLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())
        menu.addItem(item("OpenMenuBar 정보", #selector(about)))
        menu.addItem(item("OpenMenuBar 종료", #selector(quit)))
        return menu
    }

    private func returnDelayItem() -> NSMenuItem {
        let parent = NSMenuItem(title: "다시 내려오는 시간", action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        for seconds in TraySettings.returnDelayChoices {
            let choice = item("\(Int(seconds))초", #selector(chooseReturnDelay(_:)))
            choice.tag = Int(seconds)
            choice.state = TraySettings.returnDelay == seconds ? .on : .off
            submenu.addItem(choice)
        }
        parent.submenu = submenu
        return parent
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func hide() {
        onHide?()
    }

    @objc private func chooseReturnDelay(_ sender: NSMenuItem) {
        TraySettings.returnDelay = TimeInterval(sender.tag)
    }

    @objc private func toggleHover() {
        TraySettings.hoverToReturn.toggle()
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSLog("OpenMenuBar: 로그인 시 실행 변경 실패 \(error)")
        }
    }

    @objc private func about() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(nil)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
