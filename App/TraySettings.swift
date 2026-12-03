import Foundation

/// OpenMenuBar 자체 설정. … 메뉴에서 바꾸고 UserDefaults에 저장한다.
enum TraySettings {
    static let returnDelayChoices: [TimeInterval] = [5, 10, 30, 60]
    static let defaultReturnDelay: TimeInterval = 10

    private static let returnDelayKey = "returnDelay"
    private static let hoverToReturnKey = "hoverToReturn"

    /// ⌃로 올린 뒤 다시 내려오기까지의 시간
    static var returnDelay: TimeInterval {
        get {
            let value = UserDefaults.standard.double(forKey: returnDelayKey)
            return value > 0 ? value : defaultReturnDelay
        }
        set { UserDefaults.standard.set(newValue, forKey: returnDelayKey) }
    }

    /// 숨어 있을 때 메뉴바에 마우스를 올리면 바로 내려올지
    static var hoverToReturn: Bool {
        get { UserDefaults.standard.object(forKey: hoverToReturnKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: hoverToReturnKey) }
    }
}
