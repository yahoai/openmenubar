import SwiftUI

/// 설정 > 앱: 허용 목록과 줄에서 숨긴 앱.
struct AppsSettingsView: View {
    @State private var hiddenApps = SlotPreferences.hiddenApps

    var body: some View {
        Form {
            RegisteredAppsSection()
            hiddenAppsSection
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize()
    }

    /// 줄에서 숨긴 앱. 줄의 오른쪽 클릭 메뉴로 숨기면 창이 열려 있어도 바로 나타난다.
    private var hiddenAppsSection: some View {
        Section("Hidden Apps") {
            if hiddenApps.isEmpty {
                Text("Apps you hide from the row appear here.").foregroundStyle(.secondary)
            }
            ForEach(hiddenApps.sorted { $0.value < $1.value }, id: \.key) { key, name in
                HStack {
                    Text(verbatim: name)
                    Spacer()
                    Button("Show") { SlotPreferences.unhide(key) }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            hiddenApps = SlotPreferences.hiddenApps
        }
    }
}
