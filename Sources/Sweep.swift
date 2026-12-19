import AppKit

// One short sweep per visible section. Only the detached snow is animated.
final class Snowfall {
  struct Piece {
    let layer: CALayer
    let path: Flight
    let delay, spin, mass: CGFloat
  }
  let group = CALayer()
  private var pieces: [Piece] = []
  private var piles: [(layer: CAGradientLayer, range: Range<Int>, total: CGFloat)] = []
  private var spray: [(dot: CALayer, path: Flight, start: CGFloat)] = []
  private var elapsed: CGFloat = 0
  private var lastImpact: CGFloat = 0
  private var inFlight = true

  init(edge: Ledge, frame: CGRect, sweep: Sweep, parent: CALayer) {
    group.frame = parent.bounds
    parent.addSublayer(group)
    let left = edge.range.lowerBound
    let length = edge.range.upperBound - left
    let sections = max(1, Int((length / 340).rounded()))
    let weights = (0..<sections).map { _ in CGFloat.random(in: 0.72...1.28) }
    let sum = weights.reduce(0, +)
    var a = left
    let base = parent.bounds.height
    let dir = sweep.direction
    for i in 0..<sections {
      let span = length * weights[i] / sum
      defer { a += span }
      let push = sweep.strength * CGFloat.random(in: 0.65...1.25)
      let center = min(
        parent.bounds.width - 20, max(20, a + span * 0.5 + dir * min(105, span * 0.26) * push))
      let first = pieces.count
      var total: CGFloat = 0
      var x = a
      var clusterEnd = a
      var release: CGFloat = 0
      while x < a + span - 0.001 {
        if x >= clusterEnd {
          clusterEnd = x + CGFloat.random(in: 28...96)
          release = CGFloat.random(in: 0...0.19)
        }
        let w = min(CGFloat.random(in: 5...23), a + span - x)
        let mid = x + w / 2
        x += w
        let taper = min(1, min(mid - frame.minX - 8, frame.maxX - 8 - mid) / 10)
        let h = min(edge.y - edge.ceiling, sweep.drift.height(mid - frame.minX) * taper)
        guard h > 0.12 else { continue }
        let fraction = (mid - left) / length
        let delay =
          (0.23 * (dir > 0 ? fraction : 1 - fraction) + release + CGFloat.random(in: 0...0.035))
          / sqrt(sweep.strength)
        let start = CGPoint(x: mid, y: edge.y - h / 2)
        let mass = w * h
        total += mass
        let target = min(
          parent.bounds.width - 4,
          max(4, center + (mid - a - span / 2) * 0.56 + CGFloat.random(in: -21...21)))
        add(
          start: start, end: CGPoint(x: target, y: base),
          size: CGSize(width: w + 0.6, height: max(0.7, h)), delay: delay, mass: mass, dir: dir)
        for _ in 0..<min(4, Int(mass / 65) + 1) {
          let d = CGFloat.random(in: 0.9...3.1)
          add(
            start: CGPoint(x: mid + CGFloat.random(in: -0.4...0.4) * w, y: start.y),
            end: CGPoint(
              x: min(
                parent.bounds.width - 1, max(1, mid + dir * push * CGFloat.random(in: -40...180))),
              y: base),
            size: CGSize(width: d, height: d), delay: delay, mass: 0, dir: dir)
        }
      }
      guard total > 0 else { continue }
      let mound = CAGradientLayer()
      // Build the ridge from actual impact locations instead of scaling a fixed dome.
      let impacts = pieces[first...].filter { $0.mass > 0 }
      let x0 = max(0, (impacts.map { $0.path.end.x }.min() ?? center) - 46)
      let x1 = min(parent.bounds.width, (impacts.map { $0.path.end.x }.max() ?? center) + 46)
      mound.bounds = CGRect(x: 0, y: 0, width: x1 - x0, height: 36)
      mound.anchorPoint = CGPoint(x: 0, y: 1)
      mound.position = CGPoint(x: x0, y: base)
      mound.colors = [
        NSColor.white.cgColor, NSColor.white.cgColor,
        CGColor(red: 0.71, green: 0.85, blue: 0.98, alpha: 0.98),
      ]
      mound.locations = [0, 0.73, 1]
      let mask = CAShapeLayer()
      mask.frame = mound.bounds
      mound.mask = mask
      mound.opacity = 0
      group.addSublayer(mound)
      piles.append((mound, first..<pieces.count, total))
    }
  }

  private func add(
    start: CGPoint, end: CGPoint, size: CGSize, delay: CGFloat, mass: CGFloat, dir: CGFloat
  ) {
    let dust = mass == 0
    let bit = CAShapeLayer()
    bit.bounds = CGRect(origin: .zero, size: size)
    if dust {
      bit.path = CGPath(ellipseIn: bit.bounds, transform: nil)
      bit.opacity = 0
    } else {
      let contour = CGMutablePath()
      for j in 0..<18 {
        let angle = CGFloat(j) * 2 * .pi / 18
        let radius = CGFloat.random(in: 0.41...0.59)
        let point = CGPoint(
          x: size.width * (0.5 + radius * cos(angle)), y: size.height * (0.5 + radius * sin(angle)))
        if j == 0 { contour.move(to: point) } else { contour.addLine(to: point) }
      }
      contour.closeSubpath()
      bit.path = contour
      bit.lineJoin = .round
      bit.strokeColor = CGColor(red: 0.73, green: 0.84, blue: 0.95, alpha: 0.85)
      bit.lineWidth = 0.65
    }
    bit.fillColor = NSColor.white.cgColor
    bit.position = start
    group.addSublayer(bit)
    let path = Flight(
      start: start, end: end, lift: dust ? .random(in: 110...245) : .random(in: 25...115),
      gravity: dust ? .random(in: 650...950) : .random(in: 1200...1750))
    pieces.append(
      Piece(layer: bit, path: path, delay: delay, spin: dir * .random(in: -3...5), mass: mass))
    if !dust { lastImpact = max(lastImpact, delay + path.duration) }
  }

  private static var freeDots: [CALayer] = []
  private func scatter(_ piece: Piece) {
    for _ in 0..<min(4, Int(piece.mass / 55)) {
      let dot = Self.freeDots.popLast() ?? CALayer()
      let r = CGFloat.random(in: 0.7...2)
      dot.bounds = CGRect(x: 0, y: 0, width: 2 * r, height: 2 * r)
      dot.cornerRadius = r
      dot.backgroundColor = NSColor.white.cgColor
      group.addSublayer(dot)
      let p = piece.path.end
      let flight = Flight(
        start: p, end: CGPoint(x: p.x + CGFloat.random(in: -40...40), y: p.y),
        lift: .random(in: 75...195), gravity: 1150)
      spray.append((dot, flight, piece.delay + piece.path.duration))
    }
  }

  private func ridge(_ mound: CAGradientLayer, _ indices: Range<Int>) {
    let path = CGMutablePath()
    let width = mound.bounds.width
    path.move(to: CGPoint(x: 0, y: 36))
    for j in 0...Int(ceil(width / 3)) {
      let x = min(width, CGFloat(j) * 3)
      var h: CGFloat = 0
      for i in indices {
        let p = pieces[i]
        guard p.mass > 0, elapsed >= p.delay + p.path.duration else { continue }
        let d = x + mound.position.x - p.path.end.x
        if abs(d) < 46 { h += p.mass * exp(-d * d / 300) / 33 }
      }
      path.addLine(to: CGPoint(x: x, y: 36 - 34 * tanh(h / 34)))
    }
    path.addLine(to: CGPoint(x: width, y: 36))
    path.closeSubpath()
    (mound.mask as? CAShapeLayer)?.path = path
  }

  func advance(_ dt: CGFloat) -> Bool {
    elapsed += dt
    let melt = min(1, max(0, (elapsed - lastImpact - 1.1) / 7))
    if melt >= 1 || piles.isEmpty {
      group.removeFromSuperlayer()
      return false
    }
    // No geometry or opacity changes during the hold before melting.
    if !inFlight && spray.isEmpty && melt == 0 { return true }
    var active = false
    for pile in piles {
      var landed: CGFloat = inFlight ? 0 : pile.total
      var changed = false
      if inFlight {
        for i in pile.range {
          let piece = pieces[i]
          let t = elapsed - piece.delay
          let u = max(0, t / piece.path.duration)
          if u >= 1 && t - dt < piece.path.duration {
            active = true
            if piece.mass > 0 {
              changed = true
              scatter(piece)
            }
            piece.layer.position = piece.path.end
            landed += piece.mass
            continue
          }
          if u >= 1 {
            if piece.layer.superlayer != nil { piece.layer.removeFromSuperlayer() }
            landed += piece.mass
            continue
          }
          active = true
          if t < 0 { continue }
          piece.layer.position = piece.path.position(t)
          if piece.mass == 0 {
            piece.layer.position.x += 14 * sin(piece.spin * t) * sin(.pi * u)
            piece.layer.opacity = Float(min(1, u * 22) * (1 - 0.65 * u * u))
          } else {
            let scale = 1 - 0.45 * min(1, u * 4)
            piece.layer.setAffineTransform(
              CGAffineTransform(rotationAngle: piece.spin * u).scaledBy(x: scale, y: 1))
          }
        }
      }
      if changed { ridge(pile.layer, pile.range) }
      let amount = landed / pile.total
      let remaining = 1 - melt * melt * (3 - 2 * melt)
      pile.layer.opacity = Float(min(1, amount * 10) * min(1, remaining * 3))
      pile.layer.setAffineTransform(
        CGAffineTransform(
          scaleX: 1, y: remaining))
    }
    if inFlight && !active { pieces.removeAll() }
    inFlight = active
    spray.removeAll { particle in
      let age = elapsed - particle.start
      if age >= particle.path.duration {
        particle.dot.removeFromSuperlayer()
        if Self.freeDots.count < 64 { Self.freeDots.append(particle.dot) }
        return true
      }
      particle.dot.position = particle.path.position(age)
      particle.dot.opacity = Float(1 - age / particle.path.duration)
      return false
    }
    return true
  }
}
