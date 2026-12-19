import AppKit

let scene = NSImage(contentsOfFile: "Assets/Winter.png")!
let ink = NSColor(srgbRed: 0.045, green: 0.19, blue: 0.37, alpha: 1)
for scale in 1...2 {
  let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 720*scale, pixelsHigh: 480*scale,
      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
  bitmap.size = NSSize(width: 720, height: 480)
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
  NSGraphicsContext.current!.imageInterpolation = .high
  scene.draw(in: NSRect(origin: .zero, size: bitmap.size))
  func label(_ text: NSString, _ y: CGFloat, _ font: NSFont) {
    let attributes: [NSAttributedString.Key:Any] = [.font: font, .foregroundColor: ink]
    let size = text.size(withAttributes: attributes)
    text.draw(at: CGPoint(x: (720-size.width)/2, y: 480-y-size.height/2), withAttributes: attributes)
  }
  label("Total Jingle Bells", 78, .systemFont(ofSize: 36, weight: .bold))
  label("Перетащите приложение в папку «Программы»", 119, .systemFont(ofSize: 17, weight: .medium))
  label("Drag the app to the Applications folder", 144, .systemFont(ofSize: 17, weight: .medium))
  let arrow = NSBezierPath()
  arrow.lineWidth = 6
  arrow.lineCapStyle = .round
  arrow.lineJoinStyle = .round
  arrow.move(to: CGPoint(x: 316, y: 262))
  arrow.line(to: CGPoint(x: 404, y: 262))
  arrow.move(to: CGPoint(x: 384, y: 282))
  arrow.line(to: CGPoint(x: 404, y: 262))
  arrow.line(to: CGPoint(x: 384, y: 242))
  ink.setStroke()
  arrow.stroke()
  NSGraphicsContext.current = nil
  try bitmap.tiffRepresentation!.write(to: URL(fileURLWithPath: ".build/scene-\(scale).tiff"))
}
