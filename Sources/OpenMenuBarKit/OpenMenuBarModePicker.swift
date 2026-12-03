import SwiftUI

/// 앱 설정 화면에 넣는 표시 위치 선택기.
/// 예: `@AppStorage("menuBarLocation") var mode = OpenMenuBarMode.automatic` 와 함께 쓴다.
public struct OpenMenuBarModePicker: View {
    @Binding private var selection: OpenMenuBarMode

    public init(selection: Binding<OpenMenuBarMode>) {
        _selection = selection
    }

    public var body: some View {
        Picker("Menu Bar Location", selection: $selection) {
            Text("Automatic").tag(OpenMenuBarMode.automatic)
            Text("Menu Bar").tag(OpenMenuBarMode.menuBar)
            Text("OpenMenuBar").tag(OpenMenuBarMode.openMenuBar)
        }
    }
}
