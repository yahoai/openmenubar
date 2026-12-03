import AppKit

/// 줄 배경. 디자인마다 재료(흐림, 단색, 유리)와 모서리가 다르다.
/// 불투명도는 이 뷰에만 준다. 아이콘과 글자(TrayBarView의 스택)는 형제 뷰라 흐려지지 않는다.
/// 시안: .workflow/directive/settings.html "바 디자인 후보"
final class TrayBackgroundView: NSView {
    static let tabRadius: CGFloat = 10
    static let notchRadius: CGFloat = 12

    private let blur = NSVisualEffectView()
    private let fill = NSView()
    /// macOS 26 이상의 진짜 유리. 그 아래 버전은 맑은 흐림 재료로 대신한다.
    private var glass: NSView?
    private var style: TraySettings.BarStyle = .menuBar

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.wantsLayer = true
        fill.wantsLayer = true
        var layers: [NSView] = [blur, fill]
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            self.glass = glass
            layers.append(glass)
        }
        for view in layers {
            view.frame = bounds
            view.autoresizingMask = [.width, .height]
            addSubview(view)
        }
    }

    required init?(coder: NSCoder) {
        nil
    }

    func apply(style: TraySettings.BarStyle, position: TraySettings.Position, opacity: CGFloat, height: CGFloat) {
        self.style = style
        alphaValue = opacity
        let realGlass = style == .glass ? glass : nil
        blur.isHidden = style == .solid || style == .notch || realGlass != nil
        blur.material = style == .glass ? .fullScreenUI : .menu
        fill.isHidden = style != .solid && style != .notch
        glass?.isHidden = realGlass == nil

        let shape = Self.shape(style: style, position: position, height: height)
        for view in [self, blur, fill] {
            view.layer?.cornerRadius = shape.radius
            view.layer?.cornerCurve = .continuous
            view.layer?.maskedCorners = shape.corners
        }
        if #available(macOS 26.0, *), let glass = realGlass as? NSGlassEffectView {
            glass.cornerRadius = shape.radius
        }
        // 떠 있는 디자인은 가는 테두리로 경계를 잡는다. 진짜 유리는 자기 테두리가 있다.
        layer?.borderWidth = style == .capsule || (style == .glass && realGlass == nil) ? 1 : 0
        updateColors()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    /// 탭 모양은 화면 끝에 붙지 않은 쪽 아래만 둥글다. 캡슐은 알약, 유리는 네 모서리 모두.
    private static func shape(
        style: TraySettings.BarStyle,
        position: TraySettings.Position,
        height: CGFloat
    ) -> (radius: CGFloat, corners: CACornerMask) {
        let all: CACornerMask = [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        let tab: CACornerMask = switch position {
        case .left: [.layerMaxXMinYCorner]
        case .center: [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        case .right: [.layerMinXMinYCorner]
        }
        return switch style {
        case .menuBar, .solid: (tabRadius, tab)
        case .notch: (notchRadius, tab)
        case .capsule: (height / 2, all)
        case .glass: (tabRadius, all)
        }
    }

    /// 동적 색은 지금 모양(라이트/다크)으로 풀어서 레이어에 넣는다.
    private func updateColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            fill.layer?.backgroundColor = style == .notch
                ? NSColor.black.cgColor
                : NSColor.windowBackgroundColor.cgColor
            layer?.borderColor = style == .glass
                ? NSColor.white.withAlphaComponent(0.35).cgColor
                : NSColor.separatorColor.cgColor
        }
    }
}
