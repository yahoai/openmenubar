import AppKit
import SwiftUI

/// 설정 창의 앱 목록: 허용 창에서 답한 앱들. 스위치로 허용을 바꾸고, 지우면 다음 연결 때 처음부터 다시 등록한다.
/// 앱마다 줄에서 쓸 너비와 보일 아이템 수를 고른다 (PROTOCOL.md 8, 사용자가 풀거나 좁힐 수 있다).
struct RegisteredAppsSection: View {
    @ObservedObject private var registry = AppRegistry.shared
    /// 고른 값은 UserDefaults에 있으므로, 고를 때마다 올려서 다시 그린다
    @State private var revision = 0
    private static let widths = [120, 240, 360]
    private static let itemCounts = [1, 3, 4]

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
            limitsMenu(key)
            Button(role: .destructive) {
                registry.remove(key)
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
            .help(Text("Remove"))
        }
    }

    /// 줄에서 쓸 너비와 보일 아이템 수. 단추에는 지금 값("180 pt · 2", 제한 없음은 ∞)을 보이고,
    /// 누르면 두 값을 하위 메뉴로 고른다. 한 줄에 컨트롤을 여럿 두면 grouped Form이 줄을 늘려서 메뉴로 모았다.
    private func limitsMenu(_ key: String) -> some View {
        _ = revision
        let width = SlotPreferences.width(for: key)
        let items = SlotPreferences.items(for: key)
        let widthText = width == SlotPreferences.noLimit ? "∞" : "\(width ?? Int(SlotPreferences.defaultWidth)) pt"
        let itemsText = items == SlotPreferences.noLimit ? "∞" : "\(items ?? SlotPreferences.defaultItems)"
        return Menu {
            limitPicker("Width", key: key, name: "width", values: Self.widths) { Text("\($0) pt") }
            limitPicker("Items", key: key, name: "items", values: Self.itemCounts) { Text(verbatim: "\($0)") }
        } label: {
            Text(verbatim: "\(widthText) · \(itemsText)").monospacedDigit()
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help(Text("Width and items in the row"))
    }

    /// 기본값, 몇 가지 값, 제한 없음. 기본값은 nil로 저장해서 나중에 기본값이 바뀌면 따라간다.
    private func limitPicker(
        _ title: LocalizedStringKey, key: String, name: String, values: [Int],
        label: @escaping (Int) -> Text
    ) -> some View {
        _ = revision
        let current = SlotPreferences.appLimits[key]?[name]
        let defaultValue = name == "width" ? Int(SlotPreferences.defaultWidth) : SlotPreferences.defaultItems
        return Picker(title, selection: Binding(
            get: { current ?? -1 },
            set: {
                SlotPreferences.setLimit(name, $0 == -1 ? nil : $0, for: key)
                revision += 1
            }
        )) {
            Text("Default (\(label(defaultValue)))").tag(-1)
            ForEach(values, id: \.self) { label($0).tag($0) }
            Text("No Limit").tag(SlotPreferences.noLimit)
        }
    }
}
