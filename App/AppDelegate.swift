import AppKit

@main
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static var retained: AppDelegate?

    private let store = TrayStore()
    private var panel: TrayPanelController?
    private var server: TrayServer?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        retained = delegate
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel = TrayPanelController(store: store)
        let server = TrayServer(store: store)
        server.start()
        self.server = server
    }
}
