import AppKit

/// GitHub Releases의 최신 태그를 지금 버전과 비교해 알린다. 내려받기는 릴리스 페이지를 연다.
/// 자동 확인은 새 버전이 있을 때만 알리고 실패는 조용히 넘긴다 (저장소 비공개 중 404 포함).
/// 사용자가 직접 확인하면 결과를 늘 보여준다.
/// ponytail: 설치는 하지 않는다 (brew cask와 경로가 갈리지 않게). 앱 안 자동 설치가 필요하면 Sparkle로 바꾼다.
final class UpdateChecker {
    static let shared = UpdateChecker()
    static let interval: TimeInterval = 24 * 60 * 60

    private struct Release: Decodable {
        let tagName: String
        let htmlURL: URL

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case htmlURL = "html_url"
        }
    }

    private var timer: Timer?

    /// 시작할 때 한 번, 그 뒤 하루마다. 자동 확인이 꺼져 있으면 그때그때 건너뛴다.
    func start() {
        checkAutomatically()
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in
            self?.checkAutomatically()
        }
    }

    func check(userInitiated: Bool) {
        guard let url = URL(string: "https://api.github.com/repos/yahoai/openmenubar/releases/latest") else { return }
        URLSession.shared.dataTask(with: url) { data, response, _ in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            let release = ok ? data.flatMap { try? JSONDecoder().decode(Release.self, from: $0) } : nil
            DispatchQueue.main.async {
                self.present(release, userInitiated: userInitiated)
            }
        }.resume()
    }

    private func checkAutomatically() {
        guard TraySettings.checksForUpdates else { return }
        check(userInitiated: false)
    }

    private func present(_ release: Release?, userInitiated: Bool) {
        let current = TraySettings.version
        let alert = NSAlert()
        guard let release else {
            guard userInitiated else { return }
            alert.messageText = String(localized: "Couldn't check for updates")
            alert.informativeText = String(localized: "Check your internet connection and try again.")
            show(alert)
            return
        }
        // 앱 태그는 app-X.Y.Z (RELEASING.md). 접두어 없는 SDK 태그는 앱 업데이트가 아니므로 지금 버전으로 본다.
        let latest = release.tagName.hasPrefix("app-") ? String(release.tagName.dropFirst(4)) : current
        guard latest.compare(current, options: .numeric) == .orderedDescending else {
            guard userInitiated else { return }
            alert.messageText = String(localized: "You're up to date")
            alert.informativeText = String(localized: "OpenMenuBar \(current) is the latest version.")
            show(alert)
            return
        }
        alert.messageText = String(localized: "OpenMenuBar \(latest) is available")
        alert.informativeText = String(localized: "You have \(current).")
        alert.addButton(withTitle: String(localized: "Download"))
        alert.addButton(withTitle: String(localized: "Later"))
        if show(alert) == .alertFirstButtonReturn {
            NSWorkspace.shared.open(release.htmlURL)
        }
    }

    @discardableResult
    private func show(_ alert: NSAlert) -> NSApplication.ModalResponse {
        // macOS 26은 알림 아이콘이 앱 아이콘과 같은 이미지면 생략한다. 따로 만든 이미지를 넘겨 늘 보이게 한다.
        alert.icon = NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal()
    }
}
