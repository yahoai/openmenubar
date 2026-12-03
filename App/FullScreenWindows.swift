import AppKit

/// 전체화면 앱이 떠 있는 모니터 찾기. 줄은 모든 Space에 보이는 높은 레벨 창이라
/// fullScreenAuxiliary를 주지 않아도 전체화면 Space에 그대로 나온다. 그래서 직접 판단해서 내린다.
/// 창 크기와 주인만 읽으므로 화면 기록 권한이 필요 없다. 둘 중 하나면 전체화면으로 본다.
/// - 전체화면 Space에는 Dock이 바탕화면 바로 위 레벨에 모니터 크기의 판(Fullscreen Backdrop)을 깐다.
///   노치 있는 맥은 전체화면 창이 노치 아래부터 시작해서 창 크기만으로는 최대화한 창과 구별이 안 되므로 이걸 본다.
/// - 메뉴바 자리까지 모니터 전체를 덮는 일반 레벨(0) 창 (테두리 없는 전체화면 게임, 영상 등).
enum FullScreenWindows {
    /// 전체화면 앱이 덮고 있는 모니터들의 frame (AppKit 좌표)
    static func coveredScreenFrames() -> [NSRect] {
        guard let primary = NSScreen.screens.first,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID)
                as? [[String: Any]] else { return [] }
        let ownPID = Int(ProcessInfo.processInfo.processIdentifier)
        let dockPID = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock")
            .first.map { Int($0.processIdentifier) }
        let desktop = Int(CGWindowLevelForKey(.desktopWindow))
        let desktopIcon = Int(CGWindowLevelForKey(.desktopIconWindow))
        let covering = windows.compactMap { window -> CGRect? in
            guard let layer = window[kCGWindowLayer as String] as? Int,
                  let pid = window[kCGWindowOwnerPID as String] as? Int, pid != ownPID,
                  let dict = window[kCGWindowBounds as String] as? NSDictionary else { return nil }
            let isBackdrop = pid == dockPID && layer > desktop && layer < desktopIcon
            return layer == 0 || isBackdrop ? CGRect(dictionaryRepresentation: dict) : nil
        }
        return NSScreen.screens.map(\.frame).filter { frame in
            // CG 좌표는 주 모니터 왼쪽 위가 원점이고 y가 아래로 자란다
            let y = primary.frame.maxY - frame.maxY
            let cgFrame = CGRect(x: frame.minX, y: y, width: frame.width, height: frame.height)
            return covering.contains { $0 == cgFrame }
        }
    }
}
