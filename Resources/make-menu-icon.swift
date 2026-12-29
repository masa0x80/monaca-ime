// メニューバー用アイコンを作り直す: swift Resources/make-menu-icon.swift Resources/MenuIcon.tiff
import AppKit

// 太くて角の丸い M。縦画は足先を外へ開き、真ん中は緩やかな曲線にする。左右対称。
let letter = NSBezierPath()
letter.lineWidth = 3.2
letter.lineCapStyle = .round
letter.lineJoinStyle = .round
letter.move(to: NSPoint(x: 2.2, y: 3.6))
letter.line(to: NSPoint(x: 3.9, y: 12.2))
letter.curve(
    to: NSPoint(x: 8, y: 8.8),
    controlPoint1: NSPoint(x: 5, y: 10.6), controlPoint2: NSPoint(x: 6.2, y: 8.8))
letter.curve(
    to: NSPoint(x: 12.1, y: 12.2),
    controlPoint1: NSPoint(x: 9.8, y: 8.8), controlPoint2: NSPoint(x: 11, y: 10.6))
letter.line(to: NSPoint(x: 13.8, y: 3.6))

let image = NSImage(size: NSSize(width: 16, height: 16))
for scale in [1, 2] {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 16 * scale, pixelsHigh: 16 * scale,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = image.size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor.black.setStroke()
    letter.stroke()
    NSGraphicsContext.restoreGraphicsState()
    image.addRepresentation(rep)
}
try image.tiffRepresentation!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
