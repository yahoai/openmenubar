import AppKit

/// 메뉴바 아이콘을 보일지 정한다. OpenMenuBar(클라이언트)가 연결 상태가 바뀔 때마다 update()를 부른다.
///
/// 원칙: 앱 아이콘이 어디에도 없어서 사용자가 앱으로 돌아갈 수 없는 상태를 만들지 않는다.
/// - menuBar: 늘 보인다.
/// - 호스트에 붙어 있으면 숨긴다.
/// - automatic: 끊기면 grace 뒤에 보인다 (호스트 재시작 때 깜박임 방지).
///   앱이 켜진 뒤 한 번도 못 붙었고 첫 탐색이 끝났으면 기다리지 않고 바로 보인다.
/// - openMenuBar: 사용자가 메뉴바에 두지 않기로 골랐으므로 호스트에서 끊겨도 숨긴다. 다만 다음 경우엔 보인다.
///   - 앱이 켜졌는데 호스트가 없다 (첫 탐색 실패). 로그인 때 호스트가 늦게 켜지면 붙을 때까지 메뉴바에 있다.
///   - 사용자가 이미 실행 중인 앱을 다시 열었다 (Finder, Spotlight, Dock). 호스트에 다시 붙을 때까지.
///   - 호스트가 이 앱을 받을 수 없다 (설치 안 됨, 토큰 불일치, 규약 불일치). automatic과 같다.
///   macOS 15는 에이전트 앱을 실행할 때 활성화하지 않을 때가 있어서 첫 실행은 탐색 결과로 판단한다 (2026-12 실측).
final class OpenMenuBarFallback {
    /// 끊긴 뒤 이 시간 안에 다시 붙으면 메뉴바 아이콘을 띄우지 않는다.
    static let defaultGrace: TimeInterval = 2
    /// 설치 여부를 확인할 OpenMenuBar 앱의 번들 ID
    static let hostBundleID = "com.kolee.openmenubar"

    private(set) var shows = false
    var onChange: ((Bool) -> Void)?
    /// 테스트에서 바꾼다
    var grace = OpenMenuBarFallback.defaultGrace
    var hostInstalled: () -> Bool = { OpenMenuBarFallback.isHostInstalled }

    private var mode: OpenMenuBarMode = .automatic
    private var isConnected = false
    private var isHostRefusing = false
    private var hasConnected = false
    private var firstSearchFailed = false
    private var isRevealed = false
    private var graceWork: DispatchWorkItem?
    private var observers: [NSObjectProtocol] = []

    static var isHostInstalled: Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: hostBundleID) != nil
    }

    /// 사용자가 앱을 여는 신호를 듣기 시작한다. 처음 실행은 didBecomeActive로,
    /// 이미 실행 중일 때 다시 열면 reopen Apple Event로 온다 (OpenMenuBarReopen).
    func start() {
        guard observers.isEmpty else { return }
        OpenMenuBarReopen.install()
        observers = [NSApplication.didBecomeActiveNotification, OpenMenuBarReopen.notification].map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.userOpenedApp()
            }
        }
    }

    /// isHostRefusing: 호스트가 있어도 이 앱을 받지 않는 상태 (isHostUntrusted, unsupported)
    func update(mode: OpenMenuBarMode, isConnected: Bool, isHostRefusing: Bool) {
        self.mode = mode
        self.isConnected = isConnected
        self.isHostRefusing = isHostRefusing
        if isConnected {
            hasConnected = true
            isRevealed = false
        }
        apply()
    }

    /// 후보 포트를 모두 두드렸는데 호스트가 없었다
    func searchFailed() {
        guard !hasConnected, !firstSearchFailed else { return }
        firstSearchFailed = true
        apply()
    }

    func userOpenedApp() {
        guard mode == .openMenuBar, !isConnected, !isRevealed else { return }
        isRevealed = true
        apply()
    }

    private func apply() {
        graceWork?.cancel()
        graceWork = nil
        if mode == .menuBar {
            return set(true)
        }
        if isConnected {
            return set(false)
        }
        if mode == .openMenuBar {
            if isRevealed || isHostRefusing || (!hasConnected && firstSearchFailed) {
                return set(true)
            }
            guard !hostInstalled() else { return set(false) }
        }
        showAfterGrace()
    }

    private func showAfterGrace() {
        guard !shows else { return }
        if isHostRefusing || (!hasConnected && firstSearchFailed) {
            return set(true)
        }
        let work = DispatchWorkItem { [weak self] in self?.set(true) }
        graceWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + grace, execute: work)
    }

    private func set(_ value: Bool) {
        guard shows != value else { return }
        shows = value
        onChange?(value)
    }
}
