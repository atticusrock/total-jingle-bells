import AppKit

enum Ice {
  static func length(progress: CGFloat, seed: CGFloat) -> CGFloat {
    let factor = 0.6 + 0.4 * cos(seed * 7.81)
    return 43 * min(1, max(0, (progress - 0.02) / 0.98)) * factor
  }

  struct Spike {
    let center: CGPoint
    let height: CGFloat
    let outline: CGPath
    let glint: CGPath

    init(x: CGFloat, y: CGFloat, height h: CGFloat, seed: CGFloat) {
      center = CGPoint(x: x, y: y + h / 2)
      height = h
      let w = min(6.6, 1.15 + h * 0.155)
      let tip = CGPoint(x: w * 0.28 * sin(seed), y: h / 2)
      let body = CGMutablePath()
      body.move(to: CGPoint(x: -w * 1.35, y: -h / 2))
      body.addLine(to: CGPoint(x: -w * 0.65, y: -h * 0.28))
      body.addLine(to: tip)
      body.addLine(to: CGPoint(x: w * 0.74, y: -h * 0.22))
      body.addLine(to: CGPoint(x: w * 1.3, y: -h / 2))
      body.closeSubpath()
      outline = body
      let face = CGMutablePath()
      face.move(to: CGPoint(x: -w * 0.72, y: -h / 2))
      face.addLine(to: tip)
      face.addLine(to: CGPoint(x: w * 0.12, y: -h / 2))
      face.closeSubpath()
      glint = face
    }
  }

  static let blue = CGColor(red: 0.54, green: 0.8, blue: 0.97, alpha: 0.78)
  static let rim = CGColor(red: 0.84, green: 0.96, blue: 1, alpha: 0.9)
  static let white = CGColor(gray: 1, alpha: 0.88)

  static func spikes(edge: Ledge, frame: CGRect, drift: Drift, windows: [Surface], clip: CGRect? = nil) -> [Spike] {
    guard frame.width > 145 else { return [] }
    let front = windows.prefix { $0.id != edge.id }
    var result: [Spike] = []
    for i in 0..<Int((frame.width - 100) / 32) {
      let seed = CGFloat(i) + CGFloat(edge.id % 997)
      let offset = 102 + CGFloat(i) * 32 + 11 * sin(seed * 4.74)
      let x = frame.minX + offset
      if let clip, x < clip.minX - 11 || x > clip.maxX + 11 { continue }
      guard x < frame.maxX - 12, edge.range.contains(x) else { continue }
      var h = length(progress: drift.iceProgress(offset), seed: seed)
      for w in front where w.frame.minX <= x && x < w.frame.maxX && w.frame.maxY > edge.y {
        h = min(h, w.frame.minY - edge.y)
      }
      if h > 0.35 { result.append(Spike(x: x, y: edge.y, height: h, seed: seed)) }
    }
    return result
  }

  static func draw(_ c: CGContext, edge: Ledge, frame: CGRect, drift: Drift, windows: [Surface]) {
    c.saveGState()
    defer { c.restoreGState() }
    c.clip(
      to: CGRect(
        x: edge.range.lowerBound, y: edge.y, width: edge.range.upperBound - edge.range.lowerBound,
        height: 45))
    for front in windows.prefix(while: { $0.id != edge.id }) {
      if front.frame.intersects(c.boundingBoxOfClipPath) {
        c.addRect(c.boundingBoxOfClipPath)
        c.addRect(front.frame)
        c.clip(using: .evenOdd)
      }
    }
    let clip = c.boundingBoxOfClipPath
    guard !clip.isEmpty else { return }
    for spike in spikes(edge: edge, frame: frame, drift: drift, windows: windows, clip: clip) {
      c.saveGState()
      c.translateBy(x: spike.center.x, y: spike.center.y)
      c.addPath(spike.outline)
      c.setFillColor(blue)
      c.setStrokeColor(rim)
      c.setLineWidth(0.55)
      c.drawPath(using: .fillStroke)
      c.addPath(spike.glint)
      c.setFillColor(white)
      c.fillPath()
      c.restoreGState()
    }
  }
}

// Each sample records when ice reaches it. The field stays fixed throughout growth.
struct FreezeMap {
  let width, height: Int
  let arrival: [Float]
  // Adjacent samples tend to freeze together. Only the moving front
  // needs smoothstep evaluation. The mask is rebuilt exactly on reset.
  private static let span = 32
  private let limits: [SIMD2<Float>]

  init(size: CGSize) {
    let step = max(2, max(size.width, size.height) / 680)
    let w = max(2, Int(ceil(size.width / step)))
    let h = max(2, Int(ceil(size.height / step)))
    width = w
    height = h
    let scale = Float(min(w, h))
    let grid = (0..<16384).map { _ in Float.random(in: -1...1) }
    func noise(_ x: Float, _ y: Float) -> Float {
      let i = Int(x.rounded(.down))
      let j = Int(y.rounded(.down))
      let a = x - Float(i)
      let b = y - Float(j)
      let u = a * a * (3 - 2 * a)
      let v = b * b * (3 - 2 * b)
      func row(_ k: Int) -> Float {
        let start = (k & 127) * 128
        return grid[start + (i & 127)] * (1 - u) + grid[start + ((i + 1) & 127)] * u
      }
      return row(j) * (1 - v) + row(j + 1) * v
    }
    struct Seed { let x, y, birth, pace: Float }
    var seeds: [Seed] = []
    let sx = Float(w) / scale
    let sy = Float(h) / scale
    for side in 0..<4 {
      let span = side % 2 == 0 ? sx : sy
      let n = max(3, Int(span * 4))
      for i in 0..<n {
        let t = span * (Float(i) + Float.random(in: 0.03...0.97)) / Float(n)
        let x = side % 2 == 0 ? t : (side == 1 ? sx : 0)
        let y = side % 2 == 1 ? t : (side == 2 ? sy : 0)
        seeds.append(Seed(x: x, y: y, birth: .random(in: 0...0.27), pace: .random(in: 1.15...2.15)))
      }
    }
    // A few inclusions nucleate independently in the glass.
    for _ in 0..<4 {
      seeds.append(
        Seed(
          x: .random(in: 0...sx), y: .random(in: 0...sy), birth: .random(in: 0.34...0.76), pace: 2.7
        ))
    }
    var field: [Float] = []
    field.reserveCapacity(w * h)
    for j in 0..<h {
      for i in 0..<w {
        let x = Float(i) / scale
        let y = Float(j) / scale
        let u = x + 0.085 * noise(x * 5, y * 5) + 0.024 * noise(x * 21, y * 21)
        let v = y + 0.085 * noise(x * 5 + 27, y * 5) + 0.024 * noise(x * 21, y * 21 + 31)
        var time: Float = 3
        for s in seeds {
          let dx = u - s.x
          let dy = v - s.y
          time = min(time, s.birth + s.pace * sqrt(dx * dx + dy * dy))
        }
        let fine = 0.039 * noise(36 * x, 36 * y) + 0.02 * noise(90 * x, 90 * y)
        field.append(time + fine)
      }
    }
    let low = field.min()!
    let range = max(0.01, field.max()! - low)
    let values = field.map { ($0 - low) / range }
    arrival = values
    limits = stride(from: 0, to: values.count, by: Self.span).map { start in
      let block = values[start..<min(values.count, start + Self.span)]
      return SIMD2(block.min()!, block.max()!)
    }
  }

  func mask(_ progress: CGFloat) -> CGImage? {
    guard
      let c = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
      let pixels = c.data?.assumingMemoryBound(to: UInt32.self)
    else { return nil }
    let front = Float(progress) * 1.07 + 0.035
    for (index, limit) in limits.enumerated() {
      let start = index * Self.span
      let end = min(start + Self.span, arrival.count)
      if front <= limit.x || (front - limit.y) * 10 >= 1 {
        pixels.advanced(by: start).update(repeating: front <= limit.x ? 0 : UInt32.max, count: end - start)
      } else {
        for i in start..<end {
          let t = max(0, min(1, (front - arrival[i]) * 10))
          pixels[i] = UInt32(255 * t * t * (3 - 2 * t)) &* 0x0101_0101
        }
      }
    }
    return c.makeImage()
  }
}

final class Frost {
  private var glass: CALayer?
  private(set) var map: FreezeMap?
  var duration: CGFloat = 10800
  private(set) var progress: CGFloat = 0
  private var last: CGFloat = 0
  private var previous: CGFloat = -1
  func reset(at time: CGFloat) {
    last = time
    progress = 0
    previous = -1
    advance(to: time)
  }

  func configure(_ parent: CALayer, enabled: Bool, time: CGFloat) {
    glass?.removeFromSuperlayer()
    glass = nil
    map = nil
    guard enabled else { return }
    let surface = CALayer()
    surface.frame = parent.bounds
    let field = FreezeMap(size: parent.bounds.size)
    map = field
    surface.contents = Self.crystals(parent.bounds.size, field)
    let mask = CALayer()
    mask.frame = surface.bounds
    surface.mask = mask
    parent.insertSublayer(surface, at: 0)
    glass = surface
    reset(at: time)
  }

  func advance(to time: CGFloat) {
    guard let glass, let map, progress < 1 else { return }
    progress = min(1, progress + max(0, time - last) / duration)
    last = time
    // With slow growth a two-second step changes mask opacity by less than 1%.
    guard time - previous >= min(2, max(min(1, duration / 400), duration / 2000)) || progress == 1 else { return }
    previous = time
    glass.mask?.contents = map.mask(progress)
  }

  static func crystals(_ size: CGSize, _ field: FreezeMap) -> CGImage? {
    let w = size.width
    let h = size.height
    guard
      let c = CGContext(
        data: nil, width: Int(ceil(w)), height: Int(ceil(h)), bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    c.translateBy(x: 0, y: h)
    c.scaleBy(x: 1, y: -1)
    c.setLineCap(.round)
    c.setFillColor(CGColor(red: 0.76, green: 0.91, blue: 1, alpha: 0.1))
    c.fill(CGRect(origin: .zero, size: size))
    func fern(_ start: CGPoint, _ angle: CGFloat, _ length: CGFloat, _ order: Int, _ alpha: CGFloat)
    {
      let curve = CGFloat.random(in: -0.65...0.65)
      let segments = order == 0 ? 1 : (order == 1 ? 6 : 14)
      let step = length / CGFloat(segments)
      var p = start
      var path = [start]
      for i in 1...segments {
        let t = CGFloat(i) / CGFloat(segments)
        let a = angle + curve * t
        p = CGPoint(x: p.x + step * cos(a), y: p.y + step * sin(a))
        path.append(p)
        if order > 0 && length > 7 && i < segments {
          for side: CGFloat in [-1, 1] {
            let branch = length * (1 - t * 0.8) * CGFloat.random(in: 0.21...0.49)
            fern(p, a + side * CGFloat.random(in: 0.54...0.93), branch, order - 1, alpha * 0.82)
          }
        }
      }
      c.addLines(between: path)
      c.setStrokeColor(CGColor(red: 0.91, green: 0.98, blue: 1, alpha: alpha))
      c.setLineWidth(min(2, 0.55 + length * 0.008))
      c.strokePath()
    }
    for _ in 0..<Int(w * h / 13500) {
      let x = Int.random(in: 1..<max(2, field.width - 1))
      let y = Int.random(in: 1..<max(2, field.height - 1))
      let k = y * field.width + x
      guard x + 1 < field.width, y + 1 < field.height else { continue }
      let dx = field.arrival[k + 1] - field.arrival[k - 1]
      let dy = field.arrival[k + field.width] - field.arrival[k - field.width]
      let angle = CGFloat(atan2(dy, dx))
      let base = CGPoint(
        x: w * CGFloat(x) / CGFloat(field.width), y: h * CGFloat(y) / CGFloat(field.height))
      let strength = 1 - CGFloat(field.arrival[k]) * 0.72
      let radius = CGFloat.random(in: 50...185)
      let fog = CGGradient(
        colorsSpace: nil,
        colors: [
          CGColor(red: 0.83, green: 0.94, blue: 1, alpha: strength * 0.24),
          CGColor(gray: 1, alpha: 0),
        ] as CFArray, locations: nil)!
      c.drawRadialGradient(
        fog, startCenter: base, startRadius: 0, endCenter: base, endRadius: radius, options: [])
      for i in -1...1 {
        fern(base, angle + CGFloat(i) * 0.82, radius * .random(in: 0.5...1.25), 2, strength * 0.43)
      }
    }
    for _ in 0..<Int(w * h / 28) {
      c.setFillColor(CGColor(gray: 1, alpha: .random(in: 0.07...0.39)))
      c.fill(CGRect(x: .random(in: 0...w), y: .random(in: 0...h), width: 1, height: 1))
    }
    return c.makeImage()
  }
}
