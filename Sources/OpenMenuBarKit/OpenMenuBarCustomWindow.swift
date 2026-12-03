import AppKit
import QuartzCore

/// custom 아이템 칸 하나 위에 앱의 뷰를 띄우는 창 (ITEMS.md 6.3).
/// 테두리 없고 앱을 활성화하지 않으며, 모든 Space에 보이고 Mission Control에서는 빠진다.
final class OpenMenuBarCustomWindow: NSPanel {
    /// 비활성 창에서도 첫 클릭을 바로 받도록 감싼다
    private final class Container: NSView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
            true
        }
    }

    init(content: NSView) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        alphaValue = 0
        let container = Container()
        content.frame = container.bounds
        content.autoresizingMask = [.width, .height]
        container.addSubview(content)
        contentView = container
    }

    /// spot으로 옮긴다. 시작 시각이 지났으면 남은 시간만큼만 움직이고, 다 지났으면 바로 옮긴다.
    func move(to spot: OpenMenuBarFrame.Spot, in frame: OpenMenuBarFrame) {
        level = NSWindow.Level(rawValue: frame.level + 1)
        appearance = NSAppearance(named: spot.isDark ? .darkAqua : .aqua)
        orderFrontRegardless()
        let wait = frame.start - CACurrentMediaTime()
        let remaining = frame.duration + min(wait, 0)
        guard remaining > 0 else {
            setFrame(spot.rect, display: true)
            alphaValue = spot.alpha
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + max(wait, 0)) { [weak self] in
            NSAnimationContext.runAnimationGroup { context in
                context.duration = remaining
                context.timingFunction = Self.timing(frame.curve)
                self?.animator().setFrame(spot.rect, display: true)
                self?.animator().alphaValue = spot.alpha
            }
        }
    }

    private static func timing(_ curve: String) -> CAMediaTimingFunction {
        let name: CAMediaTimingFunctionName = switch curve {
        case "linear": .linear
        case "easeIn": .easeIn
        case "easeInOut": .easeInEaseOut
        default: .easeOut
        }
        return CAMediaTimingFunction(name: name)
    }
}
