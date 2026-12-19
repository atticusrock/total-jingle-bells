import AppKit

struct Blink {
  enum Pattern: Int, CaseIterable {
    case alternating, wave, sparkle, steady
    var title: String {
      switch self {
      case .alternating: return NSLocalizedString("Alternating", comment: "")
      case .wave: return NSLocalizedString("Chasing Lights", comment: "")
      case .sparkle: return NSLocalizedString("Twinkle", comment: "")
      case .steady: return NSLocalizedString("Steady", comment: "")
      }
    }
  }
  static let periods = [2.4, 1.2, 0.8, 0.55]
  static let lows = [0.55, 0.22, 0.06]
  var pattern: Pattern = .alternating
  var period = 1.2
  var low = 0.22

  // Slow pulses spend at least half a second on each fade.
  func standaloneRate(saving: Bool, thermalLimit: Int) -> Int {
    guard pattern != .steady else { return 0 }
    let preferred = saving && period >= 2.4 ? 20 : 30
    return thermalLimit == 0 ? preferred : min(preferred, thermalLimit)
  }

  func animation(index: Int, count: Int, start: Double) -> CAKeyframeAnimation? {
    guard pattern != .steady else { return nil }
    let pulse = CAKeyframeAnimation(keyPath: "opacity")
    pulse.beginTime = start
    pulse.repeatCount = .infinity
    pulse.duration = period
    let phase: Double
    switch pattern {
    case .alternating:
      phase = index.isMultiple(of: 2) ? 0 : 0.5
      pulse.values = [1.0, 1.0, low, low, 1.0]
      pulse.keyTimes = [0, 0.21, 0.5, 0.71, 1]
    case .wave:
      // Fit an integral number of waves around the entire perimeter.
      phase =
        1 - (Double(index * max(1, count / 10)) / Double(count)).truncatingRemainder(dividingBy: 1)
      pulse.values = [1.0, 0.87, low, low, 1.0]
      pulse.keyTimes = [0, 0.12, 0.55, 0.82, 1]
    case .sparkle:
      phase = (Double(index) * 0.61803398875).truncatingRemainder(dividingBy: 1)
      pulse.duration *= 1 + 0.42 * (Double(index * 37 % 101) / 100)
      pulse.values = [low, 1.0, 0.9, low, low]
      pulse.keyTimes = [0, 0.22, 0.32, 0.65, 1]
    case .steady: return nil
    }
    pulse.timeOffset = phase * pulse.duration
    pulse.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 4)
    return pulse
  }
}

enum Lights {
  static let colors: [NSColor] = [
    .systemRed, .systemYellow, .systemTeal, .systemPink,
    .systemGreen, .systemOrange, .systemBlue, .systemPurple,
  ]

  static func bulb(_ color: NSColor, bright: Bool) -> CGImage {
    let c = CGContext(
      data: nil, width: 96, height: 96, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x: 2, y: 2)
    c.translateBy(x: 24, y: 33)
    c.scaleBy(x: 1, y: -1)
    if bright {
      let halo = CGGradient(
        colorsSpace: nil,
        colors: [
          color.withAlphaComponent(0.94).cgColor, color.withAlphaComponent(0.42).cgColor,
          color.withAlphaComponent(0).cgColor,
        ] as CFArray, locations: [0, 0.42, 1])!
      let center = CGPoint(x: 0, y: 9)
      c.drawRadialGradient(
        halo, startCenter: center, startRadius: 0, endCenter: center, endRadius: 23, options: [])
      c.scaleBy(x: 1.28, y: 1.22)
    }
    c.setShadow(offset: .zero, blur: 20, color: color.cgColor)
    c.setFillColor(color.cgColor)
    let bulb = CGRect(x: -4.3, y: 3, width: 8.6, height: 13)
    c.fillEllipse(in: bulb)
    c.setShadow(offset: .zero, blur: 7, color: color.cgColor)
    c.fillEllipse(in: bulb)
    c.setShadow(offset: .zero, blur: 0, color: nil)
    c.setFillColor(CGColor(gray: 1, alpha: bright ? 1 : 0.85))
    c.fillEllipse(in: CGRect(x: -2.1, y: 6, width: 3.2, height: 6))
    c.setFillColor(CGColor(red: 0.05, green: 0.21, blue: 0.19, alpha: 1))
    c.fill(CGRect(x: -3, y: -1, width: 6, height: 5.5))
    return c.makeImage()!
  }

  static func install(
    on layer: CALayer, in rect: CGRect, scale: CGFloat, bright: Bool, blink: Blink = Blink(), nativeRate: Bool = false
  ) {
    layer.sublayers = nil
    let images = colors.map { bulb($0, bright: bright) }
    let corners = [
      CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
      CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY),
    ]
    var index = 0
    for side in 0..<4 {
      let length = side.isMultiple(of: 2) ? rect.width : rect.height
      let spans = max(1, Int((length / 240).rounded()))
      let width = length / CGFloat(spans)
      let cable = CGMutablePath()
      cable.move(to: .zero)
      for i in 0..<spans {
        let x = CGFloat(i) * width
        cable.addQuadCurve(
          to: CGPoint(x: x + width, y: 0), control: CGPoint(x: x + width / 2, y: 19))
      }
      let wire = CAShapeLayer()
      wire.bounds = CGRect(x: 0, y: 0, width: length, height: 40)
      wire.anchorPoint = .zero
      wire.position = corners[side]
      wire.contentsScale = scale
      wire.setAffineTransform(CGAffineTransform(rotationAngle: CGFloat(side) * .pi / 2))
      wire.path = cable
      wire.fillColor = nil
      wire.strokeColor = CGColor(red: 0.03, green: 0.16, blue: 0.15, alpha: 0.88)
      wire.lineWidth = 1.6
      layer.addSublayer(wire)
      for i in 0..<(spans * 5) {
        let u = (CGFloat(i % 5) + 0.5) / 5
        let light = CALayer()
        light.bounds = CGRect(x: 0, y: 0, width: 48, height: 48)
        light.anchorPoint = CGPoint(x: 0.5, y: 15.0 / 48)
        light.position = CGPoint(x: (CGFloat(i) + 0.5) * width / 5, y: 38 * u * (1 - u))
        light.contents = images[index % images.count]
        light.setAffineTransform(CGAffineTransform(rotationAngle: 0.35 * sin(CGFloat(index) * 2.1)))
        wire.addSublayer(light)
        index += 1
      }
    }

    let bulbs = (layer.sublayers ?? []).flatMap { $0.sublayers ?? [] }
    let start = CACurrentMediaTime()
    // Core Animation copies animations on insertion. Share the two templates
    // without flattening overlapping halos or changing their blending order.
    let pair = blink.pattern == .alternating
      ? (0..<2).map { blink.animation(index: $0, count: bulbs.count, start: start) } : []
    for (i, light) in bulbs.enumerated() {
      if let animation = pair.isEmpty ? blink.animation(index: i, count: bulbs.count, start: start) : pair[i % 2] {
        // Use the same compositor cadence as the snow. The clock of the
        // common desktop layer can also be stepped for thermal protection.
        if !nativeRate {
          animation.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 30, preferred: 30)
        }
        light.add(animation, forKey: "glow")
      }
    }
  }
}
