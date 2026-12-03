import Foundation

/// 앱 아이콘을 어디에 둘지. 앱은 이 선택지를 자기 설정 화면에 노출한다.
public enum OpenMenuBarMode: String, CaseIterable {
    /// OpenMenuBar가 있으면 OpenMenuBar, 없으면 메뉴바 (기본)
    case automatic
    /// 항상 메뉴바
    case menuBar
    /// OpenMenuBar만. 없으면 표시하지 않음
    case openMenuBar
}
