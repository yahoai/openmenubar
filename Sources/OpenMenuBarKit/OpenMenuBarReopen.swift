import AppKit
import Carbon

/// 사용자가 이미 실행 중인 앱을 다시 열었을 때(Finder, Spotlight, Dock, Launchpad) 알린다.
///
/// 아이콘 없는 에이전트 앱은 다시 열어도 이미 active로 남아 있어서 didBecomeActive가 오지 않는다
/// (2026-12 macOS 15 실측). 그래서 reopen Apple Event(kAEReopenApplication)를 직접 받는다.
/// 앱의 applicationShouldHandleReopen이 그대로 불리도록, 먼저 깔린 핸들러(NSApplication)를 뒤이어 부른다.
/// NSApplication은 실행이 끝날 때 핸들러를 깔기 때문에, 그 뒤에 건다 (그 전에 걸면 덮어써진다).
enum OpenMenuBarReopen {
    static let notification = Notification.Name("OpenMenuBarKit.appReopen")

    private static var isInstalled = false
    private static var launchObserver: NSObjectProtocol?
    private static var previousHandler: AEEventHandlerUPP?
    private static var previousRefcon: UnsafeMutableRawPointer?

    private static let handler: AEEventHandlerUPP = { event, reply, _ in
        NotificationCenter.default.post(name: OpenMenuBarReopen.notification, object: nil)
        guard let previous = OpenMenuBarReopen.previousHandler else { return OSErr(noErr) }
        return previous(event, reply, OpenMenuBarReopen.previousRefcon)
    }

    /// 여러 클라이언트가 불러도 한 번만 건다.
    static func install() {
        guard !isInstalled, launchObserver == nil else { return }
        if NSRunningApplication.current.isFinishedLaunching {
            hook()
            return
        }
        launchObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didFinishLaunchingNotification,
            object: nil,
            queue: .main
        ) { _ in
            launchObserver.map(NotificationCenter.default.removeObserver)
            launchObserver = nil
            hook()
        }
    }

    private static func hook() {
        guard !isInstalled else { return }
        isInstalled = true
        let eventClass = AEEventClass(kCoreEventClass)
        let eventID = AEEventID(kAEReopenApplication)
        var previous: AEEventHandlerUPP?
        var refcon: UnsafeMutableRawPointer?
        if AEGetEventHandler(eventClass, eventID, &previous, &refcon, false) == noErr {
            previousHandler = previous
            previousRefcon = refcon
        }
        AEInstallEventHandler(eventClass, eventID, handler, nil, false)
    }
}
