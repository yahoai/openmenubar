import Foundation

/// 앱 아이콘을 어디에 둘지. 앱은 이 선택지를 자기 설정 화면에 노출한다 (OpenMenuBarModePicker).
/// 앱이 메뉴바 아이콘을 직접 그린다면 모드로 분기하지 말고 OpenMenuBar.showsMenuBarIcon만 따른다.
public enum OpenMenuBarMode: String, CaseIterable {
    /// OpenMenuBar가 있으면 OpenMenuBar, 없으면 메뉴바 (기본)
    case automatic
    /// 항상 메뉴바
    case menuBar
    /// OpenMenuBar 줄. 메뉴바에는 두지 않지만, 앱이 호스트 없이 켜졌거나 사용자가 앱을 다시 열었거나
    /// 호스트가 설치돼 있지 않으면 메뉴바에 보인다. 아이콘이 어디에도 없어서 앱을 잃는 일은 없다.
    case openMenuBar
}
