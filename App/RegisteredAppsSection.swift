import AppKit
import SwiftUI

/// 설정 창의 앱 목록: 허용 창에서 답한 앱들. 스위치로 허용을 바꾸고, 지우면 다음 연결 때 처음부터 다시 등록한다.
struct RegisteredAppsSection: View {
    @ObservedObject private var registry = AppRegistry.shared

    var body: some View {
        Section {
            if registry.entries.isEmpty {
                Text("No apps yet. Apps that ask to show items appear here.")
                    .foregroundStyle(.secondary)
            }
            ForEach(registry.entries.sorted { $0.value.name < $1.value.name }, id: \.key) { key, entry in
                row(key, entry)
            }
        } header: {
            Text("Apps")
        } footer: {
            Text("Apps that are turned off can’t show items. A removed app has to register again from the app itself.")
                .foregroundStyle(.secondary)
        }
    }

    private func row(_ key: String, _ entry: AppRegistry.Entry) -> some View {
        HStack {
            Toggle(isOn: Binding(
                get: { entry.isAllowed },
                set: { registry.setAllowed($0, for: key) }
            )) {
                HStack {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: entry.path))
                        .resizable()
                        .frame(width: 24, height: 24)
                    VStack(alignment: .leading) {
                        Text(verbatim: entry.name)
                        Text(verbatim: "\(entry.bundleID) · \(entry.teamID ?? String(localized: "Unsigned"))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Button(role: .destructive) {
                registry.remove(key)
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
            .help(Text("Remove"))
        }
    }
}
