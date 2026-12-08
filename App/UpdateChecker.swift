import AppKit
import Sparkle

/// Sparkle로 새 버전을 확인하고, 받아서 설치하고, 다시 띄운다.
/// 피드(SUFeedURL)는 homebrew-tap 저장소의 openmenubar-appcast.xml이고 배포 스크립트가 쓴다 (RELEASING.md).
/// 자동 확인 여부는 Sparkle이 자기 키(SUEnableAutomaticChecks)로 기억하고, 하루마다 확인한다.
/// 메뉴바 아이콘이 없는 앱이라 자동 확인으로 찾은 업데이트 창이 다른 앱 뒤에 묻히지 않게 앞으로 가져온다.
final class UpdateChecker: NSObject, SPUStandardUserDriverDelegate {
    static let shared = UpdateChecker()

    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: nil, userDriverDelegate: self
    )

    var automaticallyChecks: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }

    /// 다른 호스트가 없다고 확인된 뒤에 부른다. 곧 끝날 인스턴스는 확인하지 않는다.
    func start() {
        controller.startUpdater()
    }

    func check() {
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        if handleShowingUpdate && !state.userInitiated {
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}
