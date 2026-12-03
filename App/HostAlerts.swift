import AppKit

/// 호스트끼리 부딪힐 때 사용자에게 보여 주는 안내 (PROTOCOL.md 4.3, 4.4).
enum HostAlerts {
    static func hostAlreadyRunning(_ name: String) {
        show(
            title: String(localized: "Another OpenMenuBar host is running"),
            message: String(localized: """
            \(name) is already showing the row under the menu bar. Only one host can run at a time, \
            so this app will quit. To switch, quit \(name) first.
            """)
        )
    }

    static func noFreePort() {
        let first = Int(HostProtocol.candidatePorts.first ?? 0)
        let last = Int(HostProtocol.candidatePorts.last ?? 0)
        show(
            title: String(localized: "OpenMenuBar can't start"),
            message: String(localized: "Ports \(first) to \(last) are all in use by other programs.")
        )
    }

    static func otherHostsInstalled(_ names: [String]) {
        let list = names.joined(separator: ", ")
        show(
            title: String(localized: "Other OpenMenuBar hosts are installed"),
            message: String(localized: """
            Only one host can run at a time. Also installed: \(list). You can remove the ones you don't use.
            """)
        )
    }

    private static func show(title: String, message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        // macOS 26은 알림 아이콘이 앱 아이콘과 같은 이미지면 생략한다. 따로 만든 이미지를 넘겨 늘 보이게 한다.
        alert.icon = NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
        alert.messageText = title
        alert.informativeText = message
        alert.runModal()
    }
}
