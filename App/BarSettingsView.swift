import SwiftUI

/// 설정 > 줄: 디자인, 불투명도, 위치, 모니터, 숨기기.
/// 값은 @AppStorage로 바로 저장되고, 줄은 UserDefaults 변경 알림을 받아 따라온다. 시안: .workflow/directive/settings.html
struct BarSettingsView: View {
    typealias Key = TraySettings.Key

    @AppStorage(Key.position) private var position = TraySettings.Position.right
    @AppStorage(Key.barStyle) private var barStyle = TraySettings.BarStyle.menuBar
    @AppStorage(Key.barOpacity) private var barOpacity = 1.0
    @AppStorage(Key.hideStyle) private var hideStyle = TraySettings.HideStyle.fadeUp
    @AppStorage(Key.displays) private var displays = TraySettings.Displays.pointer
    @AppStorage(Key.returnDelay) private var returnDelay: TimeInterval = 10
    @AppStorage(Key.hoverToReturn) private var hoverToReturn = true

    var body: some View {
        Form {
            barSection
            hidingSection
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize()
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
}
