import AppKit

/// `set`을 TrayItem에 반영하기 전에 거는 한도 (PROTOCOL.md 8). 아이콘 검사, 메뉴 자르기.
enum ItemLimits {
    static let maxIconPixels = 64
    static let maxMenuEntries = 50
    static let maxMenuDepth = 2

    private static let pngSignature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]

    /// PNG 아이콘이 한도를 넘으면 이유를 돌려준다. SF Symbol이나 null이면 nil.
    static func iconProblem(_ icon: Any?) -> String? {
        guard let icon = icon as? [String: Any], let base64 = icon["png"] else { return nil }
        guard let text = base64 as? String, let data = Data(base64Encoded: text),
              data.starts(with: pngSignature), let rep = NSBitmapImageRep(data: data) else {
            return "icon.png is not a base64 PNG"
        }
        if data.count > TrayItem.maxIconBytes {
            return "icon.png is \(data.count) bytes, the limit is \(TrayItem.maxIconBytes)"
        }
        if rep.pixelsWide > maxIconPixels || rep.pixelsHigh > maxIconPixels {
            return "icon.png is \(rep.pixelsWide)x\(rep.pixelsHigh) px, the limit is \(maxIconPixels)x\(maxIconPixels)"
        }
        return nil
    }

    /// 메뉴를 항목 50개(하위 메뉴 포함 전체), 2단계까지로 자른다. 배열이 아니면 그대로 둔다.
    static func cutMenu(_ value: Any?) -> Any? {
        guard let entries = value as? [[String: Any]] else { return value }
        var budget = maxMenuEntries
        return cut(entries, depth: 1, budget: &budget)
    }

    private static func cut(_ entries: [[String: Any]], depth: Int, budget: inout Int) -> [[String: Any]] {
        var result: [[String: Any]] = []
        for var entry in entries {
            guard budget > 0 else { break }
            budget -= 1
            if let submenu = entry["submenu"] as? [[String: Any]] {
                entry["submenu"] = depth < maxMenuDepth ? cut(submenu, depth: depth + 1, budget: &budget) : nil
            }
            result.append(entry)
        }
        return result
    }
}
