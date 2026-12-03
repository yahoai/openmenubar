// 앱 아이콘 PNG를 만든다. 모양은 .workflow/directive/settings.html 알림 창 로고와 같다.
// 사용: swift scripts/make-app-icon.swift App/Assets.xcassets/AppIcon.appiconset
import AppKit

let outputDir = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? ".")

/// 1024 기준으로 그리고 size에 맞춰 줄인다. macOS 아이콘 격자: 824 몸통, 사방 100 여백.
func renderIcon(size: Int) -> Data? {
    let scale = CGFloat(size) / 1024
    let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }
    ctx.scaleBy(x: scale, y: scale)

    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // 그림자 (macOS 아이콘처럼 아래로 살짝)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: CGColor(gray: 0, alpha: 0.35))
    ctx.addPath(shape)
    ctx.setFillColor(CGColor(srgbRed: 0.12, green: 0.12, blue: 0.15, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    // 몸통: CSS linear-gradient(160deg, #4b4b58, #1f1f26)
    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    let colors = [
        CGColor(srgbRed: 0x4b / 255, green: 0x4b / 255, blue: 0x58 / 255, alpha: 1),
        CGColor(srgbRed: 0x1f / 255, green: 0x1f / 255, blue: 0x26 / 255, alpha: 1),
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1]) {
        let angle = 160 * CGFloat.pi / 180
        let half = (body.width * abs(sin(angle)) + body.height * abs(cos(angle))) / 2
        let dir = CGPoint(x: sin(angle) * half, y: cos(angle) * half)
        let center = CGPoint(x: body.midX, y: body.midY)
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: center.x - dir.x, y: center.y - dir.y),
            end: CGPoint(x: center.x + dir.x, y: center.y + dir.y),
            options: []
        )
    }
    ctx.restoreGState()

    // 글리프: viewBox 16, 몸통의 30/56 크기. SVG는 y가 아래로 커서 뒤집는다.
    let glyph = body.width * 30 / 56
    let unit = glyph / 16
    let origin = CGPoint(x: body.midX - glyph / 2, y: body.midY + glyph / 2)
    func svgRect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
        let rect = CGRect(x: origin.x + x * unit, y: origin.y - (y + h) * unit, width: w * unit, height: h * unit)
        return CGPath(roundedRect: rect, cornerWidth: r * unit, cornerHeight: r * unit, transform: nil)
    }
    ctx.addPath(svgRect(1.5, 3, 13, 3, 1))
    ctx.addPath(svgRect(8, 7.5, 6.5, 3, 1.5))
    ctx.setStrokeColor(CGColor(gray: 1, alpha: 1))
    ctx.setLineWidth(1.4 * unit)
    ctx.setLineJoin(.round)
    ctx.strokePath()

    guard let image = ctx.makeImage() else { return nil }
    return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
}

// (점 크기, 배율) 짝. 파일 이름은 icon_16x16@2x.png 꼴.
let entries: [(points: Int, scale: Int)] = [16, 32, 128, 256, 512].flatMap { [($0, 1), ($0, 2)] }
var images: [[String: String]] = []
for entry in entries {
    let suffix = entry.scale == 2 ? "@2x" : ""
    let name = "icon_\(entry.points)x\(entry.points)\(suffix).png"
    guard let data = renderIcon(size: entry.points * entry.scale) else {
        fatalError("그리기 실패: \(name)")
    }
    try data.write(to: outputDir.appendingPathComponent(name))
    images.append([
        "idiom": "mac", "size": "\(entry.points)x\(entry.points)", "scale": "\(entry.scale)x", "filename": name,
    ])
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
let json = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
try json.write(to: outputDir.appendingPathComponent("Contents.json"))
print("아이콘 \(entries.count)개 → \(outputDir.path)")
