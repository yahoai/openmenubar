import AppKit

/// 메뉴바 아이콘 이미지를 호스트로 보낼 PNG로 굽는다. 호스트는 template(단색)으로 16pt에 그린다.
enum OpenMenuBarIcon {
    static let pixelHeight = 32

    static func png(named name: String) -> Data? {
        guard let image = NSImage(named: name), image.size.height > 0 else { return nil }
        let width = Int((CGFloat(pixelHeight) * image.size.width / image.size.height).rounded())
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: pixelHeight,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(x: 0, y: 0, width: width, height: pixelHeight))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }
}
