import AppKit

/// OpenMenuBar 자체 설정. 설정 창(SettingsView)이 @AppStorage로 같은 키를 쓰고, 나머지는 여기서 읽는다.
/// 기본값은 registerDefaults()로 한 곳에서 정한다.
enum TraySettings {
    static let returnDelayChoices: [TimeInterval] = [5, 10, 30, 60]

    enum Key {
        static let returnDelay = "returnDelay"
        static let hoverToReturn = "hoverToReturn"
        static let language = "language"
        static let theme = "theme"
        static let position = "position"
        static let checksForUpdates = "checksForUpdates"
        static let barStyle = "barStyle"
        static let barOpacity = "barOpacity"
        static let hideStyle = "hideStyle"
        static let displays = "displays"
    }

    /// "system"이면 macOS 언어를 따른다. 나머지는 lproj 이름.
    enum Language: String, CaseIterable {
        case system, english = "en", korean = "ko", japanese = "ja", chinese = "zh-Hans"
    }

    enum Theme: String, CaseIterable {
        case system, light, dark

        var appearance: NSAppearance? {
            switch self {
            case .system: nil
            case .light: NSAppearance(named: .aqua)
            case .dark: NSAppearance(named: .darkAqua)
            }
        }
    }

    /// 줄이 메뉴바 아래 어디에 붙는지
    enum Position: String, CaseIterable {
        case left, center, right
    }

    /// 줄 디자인. 캡슐과 유리는 메뉴바와 화면 끝에서 detachedGap만큼 떨어져 뜬다.
    enum BarStyle: String, CaseIterable {
        case menuBar, solid, notch, capsule, glass

        static let detachedGap: CGFloat = 6

        var gap: CGFloat {
            self == .capsule || self == .glass ? Self.detachedGap : 0
        }
    }

    /// 모니터가 여럿일 때 줄을 띄울 곳: 마우스가 있는 모니터 하나, 또는 모든 모니터
    enum Displays: String, CaseIterable {
        case pointer, all
    }

    /// 숨길 때와 다시 나올 때의 움직임
    enum HideStyle: String, CaseIterable {
        case fadeUp, instant
    }

    static let barOpacityRange: ClosedRange<Double> = 0.3...1

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            Key.returnDelay: 10.0,
            Key.hoverToReturn: true,
            Key.language: Language.english.rawValue,
            Key.theme: Theme.system.rawValue,
            Key.position: Position.right.rawValue,
            Key.checksForUpdates: true,
            Key.barStyle: BarStyle.menuBar.rawValue,
            Key.barOpacity: 1.0,
            Key.hideStyle: HideStyle.fadeUp.rawValue,
            Key.displays: Displays.pointer.rawValue,
        ])
    }

    /// ⌃로 올린 뒤 다시 내려오기까지의 시간
    static var returnDelay: TimeInterval {
        UserDefaults.standard.double(forKey: Key.returnDelay)
    }

    /// 숨어 있을 때 메뉴바에 마우스를 올리면 바로 내려올지
    static var hoverToReturn: Bool {
        UserDefaults.standard.bool(forKey: Key.hoverToReturn)
    }

    static var theme: Theme {
        Theme(rawValue: UserDefaults.standard.string(forKey: Key.theme) ?? "") ?? .system
    }

    static var position: Position {
        Position(rawValue: UserDefaults.standard.string(forKey: Key.position) ?? "") ?? .right
    }

    static var barStyle: BarStyle {
        BarStyle(rawValue: UserDefaults.standard.string(forKey: Key.barStyle) ?? "") ?? .menuBar
    }

    /// 배경에만 주는 불투명도. 아이콘과 글자는 그대로 둔다.
    static var barOpacity: CGFloat {
        let value = UserDefaults.standard.double(forKey: Key.barOpacity)
        return CGFloat(min(max(value, barOpacityRange.lowerBound), barOpacityRange.upperBound))
    }

    static var hideStyle: HideStyle {
        HideStyle(rawValue: UserDefaults.standard.string(forKey: Key.hideStyle) ?? "") ?? .fadeUp
    }

    static var displays: Displays {
        Displays(rawValue: UserDefaults.standard.string(forKey: Key.displays) ?? "") ?? .pointer
    }

    static var checksForUpdates: Bool {
        UserDefaults.standard.bool(forKey: Key.checksForUpdates)
    }

    /// 이번 실행에 쓰는 언어. 문구는 시작할 때 정해지므로 설정을 바꿔도 다시 시작해야 바뀐다.
    static let launchLanguage = Language(rawValue: UserDefaults.standard.string(forKey: Key.language) ?? "") ?? .english

    /// 번들이 문구를 읽기 전에(main 맨 앞) 불러야 한다.
    static func applyLanguage() {
        if launchLanguage == .system {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.set([launchLanguage.rawValue], forKey: "AppleLanguages")
        }
    }

    static var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }
}
