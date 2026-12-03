import AppKit
import QuartzCore

/// custom 아이템을 가진 앱에 그 칸의 화면 위치와 줄 모양을 알린다 (ITEMS.md 6.2).
/// 줄을 다시 그릴 때마다 불리지만, 앱마다 지난번과 달라진 것만 보낸다.
final class CustomFrames {
    /// 줄 하나의 지금(또는 움직여 갈) 모습
    struct Row {
        let bar: TrayBarView
        /// 패널이 있을(또는 움직여 갈) 화면 위치
        let frame: NSRect
        let alpha: CGFloat
        let level: Int
    }

    /// 메시지를 보내고 실제로 움직이기까지의 여유. 앱이 메시지를 받은 뒤에 같이 출발하도록.
    static let lead: CFTimeInterval = 0.05
    static let curve = "easeOut"

    var send: ((_ slotID: UUID, _ message: [String: Any]) -> Void)?
    /// "연결 id/아이템 id" -> 지난번에 보낸 내용 (at 제외)
    private var lastSent: [String: NSDictionary] = [:]

    /// duration이 0이면 바로 옮긴다. at은 지금이라 앱은 받는 대로 옮긴다.
    func update(rows: [Row], slots: [AppSlot], duration: TimeInterval) {
        var seen: Set<String> = []
        for slot in slots {
            for item in slot.items where item.customWidth != nil {
                let key = "\(slot.id)/\(item.id)"
                seen.insert(key)
                let body = message(item.id, slotID: slot.id, rows: rows, duration: duration)
                guard lastSent[key] != NSDictionary(dictionary: body) else { continue }
                lastSent[key] = NSDictionary(dictionary: body)
                let at = CACurrentMediaTime() + (duration > 0 ? Self.lead : 0)
                send?(slot.id, body.merging(["at": at]) { $1 })
            }
        }
        lastSent = lastSent.filter { seen.contains($0.key) }
    }

    private func message(_ itemID: String, slotID: UUID, rows: [Row], duration: TimeInterval) -> [String: Any] {
        let rects: [[String: Any]] = rows.compactMap { row in
            guard let spot = row.bar.customSpot(slotID: slotID, itemID: itemID) else { return nil }
            let dark = row.bar.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return [
                "x": row.frame.minX + spot.minX, "y": row.frame.minY + spot.minY,
                "w": spot.width, "h": spot.height,
                "alpha": row.alpha, "appearance": dark ? "dark" : "light",
            ]
        }
        return [
            "type": "frame", "item": itemID, "rects": rects,
            "level": rows.first?.level ?? 0, "duration": duration, "curve": Self.curve,
        ]
    }
}
