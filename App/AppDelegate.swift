import AppKit

@main
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static var retained: AppDelegate?

    private let store = TrayStore()
    private var panel: TrayPanelController?
    private var server: TrayServer?
    private var probe: HostProbe?

    static func main() {
        TraySettings.registerDefaults()
        TraySettings.applyLanguage()
        let app = NSApplication.shared
        let delegate = AppDelegate()
        retained = delegate
        app.delegate = delegate
        app.run()
    }

    /// 다른 호스트가 이미 떠 있는지 먼저 확인하고, 없을 때만 자리를 잡는다 (PROTOCOL.md 4.3).
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = TraySettings.theme.appearance
        NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { _ in NSApp.appearance = TraySettings.theme.appearance }

        let probe = HostProbe(ports: HostProtocol.candidatePorts)
        self.probe = probe
        probe.run { [weak self] outcome in self?.start(after: outcome) }
    }

    /// openmenubar-host: URL은 호스트를 띄우거나 앞으로 가져오는 것 말고는 아무것도 하지 않는다 (PROTOCOL.md 4.4).
    func application(_ application: NSApplication, open urls: [URL]) {}

    private func start(after outcome: HostProbe.Outcome) {
        probe = nil
        switch outcome {
        case .hostRunning(let name):
            HostAlerts.hostAlreadyRunning(name)
            NSApp.terminate(nil)
        case .noFreePort:
            HostAlerts.noFreePort()
            NSApp.terminate(nil)
        case .free(let port):
            panel = TrayPanelController(store: store)
            let server = TrayServer(store: store, port: port)
            server.start()
            self.server = server
            InstalledHosts.warnIfNew()
            UpdateChecker.shared.start()
        }
    }
}
