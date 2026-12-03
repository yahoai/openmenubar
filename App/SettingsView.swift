import AppKit
import ServiceManagement
import SwiftUI

/// 설정 창 내용. 값은 @AppStorage로 바로 저장되고, 줄과 테마는 UserDefaults 변경 알림을 받아 따라온다.
/// 시안: .workflow/directive/settings.html
struct SettingsView: View {
    typealias Key = TraySettings.Key

    @AppStorage(Key.language) private var language = TraySettings.Language.english
    @AppStorage(Key.theme) private var theme = TraySettings.Theme.system
    @AppStorage(Key.position) private var position = TraySettings.Position.right
    @AppStorage(Key.barStyle) private var barStyle = TraySettings.BarStyle.menuBar
    @AppStorage(Key.barOpacity) private var barOpacity = 1.0
    @AppStorage(Key.hideStyle) private var hideStyle = TraySettings.HideStyle.fadeUp
    @AppStorage(Key.displays) private var displays = TraySettings.Displays.pointer
    @AppStorage(Key.returnDelay) private var returnDelay: TimeInterval = 10
    @AppStorage(Key.hoverToReturn) private var hoverToReturn = true
    @AppStorage(Key.checksForUpdates) private var checksForUpdates = true
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var hiddenApps = SlotPreferences.hiddenApps

    var body: some View {
        Form {
            generalSection
            barSection
            hidingSection
            RegisteredAppsSection()
            hiddenAppsSection
            updatesSection
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize()
    }

    private var generalSection: some View {
        Section("General") {
            languagePicker
            if language != TraySettings.launchLanguage {
                HStack {
                    Text("Restart OpenMenuBar to use the new language.")
                    Spacer()
                    Button("Restart", action: relaunch)
                        .buttonStyle(.borderedProminent)
                }
            }
            Toggle("Launch at Login", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, enabled in setLaunchAtLogin(enabled) }
        }
    }

    private var barSection: some View {
        Section("Bar") {
            VStack(alignment: .leading, spacing: 8) {
                Text("Style")
                BarStylePicker(selection: $barStyle)
            }
            LabeledContent("Opacity") {
                HStack {
                    Slider(value: $barOpacity, in: TraySettings.barOpacityRange, step: 0.05)
                        .frame(width: 150)
                    Text(verbatim: "\(Int((barOpacity * 100).rounded()))%")
                        .foregroundStyle(.secondary)
                        .frame(width: 36, alignment: .trailing)
                }
            }
            Picker("Appearance", selection: $theme) {
                Text("System").tag(TraySettings.Theme.system)
                Text("Light").tag(TraySettings.Theme.light)
                Text("Dark").tag(TraySettings.Theme.dark)
            }
            .pickerStyle(.segmented)
            Picker("Position", selection: $position) {
                Text("Left").tag(TraySettings.Position.left)
                Text("Center").tag(TraySettings.Position.center)
                Text("Right").tag(TraySettings.Position.right)
            }
            .pickerStyle(.segmented)
            Picker("Displays", selection: $displays) {
                Text("Follow Pointer").tag(TraySettings.Displays.pointer)
                Text("All Displays").tag(TraySettings.Displays.all)
            }
            .pickerStyle(.segmented)
        }
    }

    private var hidingSection: some View {
        Section("Hiding") {
            Picker("When Hiding", selection: $hideStyle) {
                Text("Fade Out Upward").tag(TraySettings.HideStyle.fadeUp)
                Text("Hide Instantly").tag(TraySettings.HideStyle.instant)
            }
            .pickerStyle(.segmented)
            Picker("Return After", selection: $returnDelay) {
                ForEach(TraySettings.returnDelayChoices, id: \.self) { seconds in
                    Text("\(Int(seconds)) seconds").tag(seconds)
                }
            }
            Toggle("Return When Pointer Reaches Menu Bar", isOn: $hoverToReturn)
        }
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

    private var updatesSection: some View {
        Section("Updates") {
            Toggle("Check for Updates Automatically", isOn: $checksForUpdates)
            HStack {
                Text("Version")
                Text(verbatim: TraySettings.version).foregroundStyle(.secondary)
                Spacer()
                Button("Check Now") { UpdateChecker.shared.check(userInitiated: true) }
            }
        }
    }

    /// 언어 이름은 그 언어로 쓴다. "System"만 지금 언어로 번역한다.
    private var languagePicker: some View {
        Picker("Language", selection: $language) {
            Text("System").tag(TraySettings.Language.system)
            Text(verbatim: "English").tag(TraySettings.Language.english)
            Text(verbatim: "한국어").tag(TraySettings.Language.korean)
            Text(verbatim: "日本語").tag(TraySettings.Language.japanese)
            Text(verbatim: "简体中文").tag(TraySettings.Language.chinese)
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("OpenMenuBar: 로그인 시 실행 변경 실패 \(error)")
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    /// 지금 앱이 끝난 뒤 새로 열리도록 셸에 맡기고 종료한다.
    private func relaunch() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 0.5; open \"$0\"", Bundle.main.bundlePath]
        do {
            try task.run()
            NSApp.terminate(nil)
        } catch {
            NSLog("OpenMenuBar: 다시 시작 실패 \(error)")
        }
    }
}
