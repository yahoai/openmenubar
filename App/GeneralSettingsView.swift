import AppKit
import ServiceManagement
import SwiftUI

/// 설정 > 일반: 언어, 테마, 로그인 시 실행, 업데이트.
struct GeneralSettingsView: View {
    typealias Key = TraySettings.Key

    @AppStorage(Key.language) private var language = TraySettings.Language.english
    @AppStorage(Key.theme) private var theme = TraySettings.Theme.system
    @State private var checksForUpdates = UpdateChecker.shared.automaticallyChecks
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            generalSection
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
            Picker("Appearance", selection: $theme) {
                Text("System").tag(TraySettings.Theme.system)
                Text("Light").tag(TraySettings.Theme.light)
                Text("Dark").tag(TraySettings.Theme.dark)
            }
            .pickerStyle(.segmented)
            Toggle("Launch at Login", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, enabled in setLaunchAtLogin(enabled) }
        }
    }

    private var updatesSection: some View {
        Section("Updates") {
            Toggle("Check for Updates Automatically", isOn: $checksForUpdates)
                .onChange(of: checksForUpdates) { _, enabled in UpdateChecker.shared.automaticallyChecks = enabled }
            HStack {
                Text("Version")
                Text(verbatim: TraySettings.version).foregroundStyle(.secondary)
                Spacer()
                Button("Check Now") { UpdateChecker.shared.check() }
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
