import CoreGraphics
import Foundation

/// 호스트가 보낸 custom 아이템 칸의 위치와 움직임 (ITEMS.md 6.2).
public struct OpenMenuBarFrame {
    /// 줄 하나에 있는 칸. 모니터마다 줄이 있으면 여러 개다.
    public struct Spot {
        /// AppKit 전역 좌표 (포인트)
        public let rect: CGRect
        /// 줄의 불투명도. 줄이 숨으면 0
        public let alpha: CGFloat
        /// 칸 아래 줄이 어둡게 그려지는지. 시스템 테마와 다를 수 있다 (노치 스타일은 늘 어두움).
        public let isDark: Bool
    }

    public let spots: [Spot]
    /// 호스트 줄의 창 level. 앱 창은 이보다 하나 위에 둔다.
    public let level: Int
    /// 움직임이 시작되는 때 (`CACurrentMediaTime()` 값)
    public let start: CFTimeInterval
    public let duration: TimeInterval
    /// "linear", "easeIn", "easeOut", "easeInOut"
    public let curve: String

    init(_ json: [String: Any]) {
        let rects = json["rects"] as? [[String: Any]] ?? []
        spots = rects.map { rect in
            let number = { (key: String) in (rect[key] as? NSNumber)?.doubleValue ?? 0 }
            return Spot(
                rect: CGRect(x: number("x"), y: number("y"), width: number("w"), height: number("h")),
                alpha: CGFloat((rect["alpha"] as? NSNumber)?.doubleValue ?? 1),
                isDark: rect["appearance"] as? String == "dark"
            )
        }
        level = (json["level"] as? NSNumber)?.intValue ?? 0
        start = (json["at"] as? NSNumber)?.doubleValue ?? 0
        duration = (json["duration"] as? NSNumber)?.doubleValue ?? 0
        curve = json["curve"] as? String ?? "easeOut"
    }
}
