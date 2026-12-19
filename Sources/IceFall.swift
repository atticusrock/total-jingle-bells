import AppKit

// One detached icicle. Its shards exist only after impact.
final class IceFall {
  private let body: CAShapeLayer
  private let flight: Flight
  private let spin: CGFloat
  private let height: CGFloat
  private let floorY: CGFloat
  private let width: CGFloat
  private var age: CGFloat
  private var shards: [Shard] = []
  private var shattered = false

  private static func shape(_ outline: CGPath, _ glint: CGPath) -> CAShapeLayer {
    let layer = CAShapeLayer()
    let bounds = outline.boundingBoxOfPath.insetBy(dx: -1, dy: -1)
    layer.bounds = bounds
    layer.anchorPoint = CGPoint(x: -bounds.minX / bounds.width, y: -bounds.minY / bounds.height)
    layer.path = outline
    layer.fillColor = Ice.blue
    layer.strokeColor = Ice.rim
    layer.lineWidth = 0.6
    let shine = CAShapeLayer()
    shine.frame = bounds
    shine.bounds = bounds
    shine.path = glint
    shine.fillColor = Ice.white
    layer.addSublayer(shine)
    return layer
  }

  init(spike: Ice.Spike, direction: CGFloat, parent: CALayer) {
    body = Self.shape(spike.outline, spike.glint)
    body.position = spike.center
    body.zPosition = 1
    parent.addSublayer(body)
    height = spike.height
    floorY = parent.bounds.height
    width = parent.bounds.width
    age = -.random(in: 0...0.14)
    spin = direction * CGFloat.random(in: 2.5...7.2)
    let x = min(width - 8, max(8, spike.center.x + direction * CGFloat.random(in: 22...122)))
    flight = Flight(
      start: spike.center, end: CGPoint(x: x, y: floorY), lift: .random(in: 15...70), gravity: 1750)
  }

  func advance(_ dt: CGFloat) -> Bool {
    age += dt
    if age < 0 { return true }
    if !shattered {
      let angle = age * spin
      var rotation = CGAffineTransform(rotationAngle: angle)
      let position = flight.position(age)
      let bottom = body.path!.copy(using: &rotation)!.boundingBoxOfPath.maxY
      if position.y + bottom < floorY && age < flight.duration {
        body.position = position
        body.setAffineTransform(rotation)
        return true
      }
      guard let parent = body.superlayer else { return false }
      body.removeFromSuperlayer()
      shattered = true
      age = 0
      let count = max(2, Int(height / 5) + 2)
      for i in 0..<count {
        let size = max(1.6, sqrt(height) * CGFloat.random(in: 0.72...1.5))
        let dx = CGFloat.random(in: 18...130) * (i.isMultiple(of: 2) ? 1 : -1)
        shards.append(
          Shard(parent: parent, impact: CGPoint(x: position.x, y: floorY), size: size, dx: dx))
      }
    }
    // Update the array in place. Grounded shards keep the last submitted
    // scale locally instead of reading transforms back through Core Animation.
    for i in shards.indices.reversed() {
      if !shards[i].update(age) { shards.remove(at: i) }
    }
    return !shards.isEmpty
  }

  private struct Shard {
    let layer: CAShapeLayer
    let launch: Flight
    let rebound: Flight
    let spin: CGFloat
    let lifetime: CGFloat

    init(parent: CALayer, impact: CGPoint, size: CGFloat, dx: CGFloat) {
      // The local origin stays on the floor as the ice melts.
      let polygon = CGMutablePath()
      polygon.move(to: CGPoint(x: -0.52 * size, y: 0))
      polygon.addLine(to: CGPoint(x: -0.68 * size, y: -0.52 * size))
      polygon.addLine(to: CGPoint(x: 0.17 * size, y: -size))
      polygon.addLine(to: CGPoint(x: 0.62 * size, y: -0.18 * size))
      polygon.addLine(to: CGPoint(x: 0.4 * size, y: 0))
      polygon.closeSubpath()
      let face = CGMutablePath()
      face.move(to: CGPoint(x: -0.68 * size, y: -0.52 * size))
      face.addLine(to: CGPoint(x: 0.17 * size, y: -size))
      face.addLine(to: CGPoint(x: -0.05 * size, y: -0.19 * size))
      face.closeSubpath()
      layer = IceFall.shape(polygon, face)
      layer.zPosition = 2
      parent.addSublayer(layer)
      let lift = CGFloat.random(in: 125...360)
      func point(_ travel: CGFloat) -> CGPoint {
        CGPoint(x: min(parent.bounds.width - size, max(size, impact.x + travel)), y: impact.y)
      }
      launch = Flight(start: impact, end: point(dx * 0.82), lift: lift, gravity: 1550)
      rebound = Flight(start: launch.end, end: point(dx), lift: lift * 0.32, gravity: 1550)
      spin = dx.sign == .minus ? -2 * .pi : 2 * .pi
      lifetime = CGFloat.random(in: 5.5...9)
    }

    private var submitted: CGFloat?
    mutating func update(_ age: CGFloat) -> Bool {
      let settled = age - launch.duration - rebound.duration
      if settled < 0 {
        let first = age < launch.duration
        let path = first ? launch : rebound
        let t = first ? age : age - launch.duration
        layer.position = path.position(t)
        let angle = first ? spin * t / path.duration : 0.6 * sin(.pi * t / path.duration)
        layer.setAffineTransform(CGAffineTransform(rotationAngle: angle))
        return true
      }
      if settled >= lifetime {
        layer.removeFromSuperlayer()
        return false
      }
      let t = max(0, (settled - 0.7) / (lifetime - 0.7))
      let remaining = 1 - t * t * (3 - 2 * t)
      // Once grounded, motion is subpixel. Submit only visible changes,
      // keeping the exact impact and lifetime for each fragment.
      if let submitted, abs(submitted - remaining) < 0.003 {
        return true
      }
      if submitted == nil { layer.position = rebound.end }
      submitted = remaining
      layer.setAffineTransform(CGAffineTransform(scaleX: 0.55 + 0.45 * remaining, y: remaining))
      layer.opacity = Float(min(1, remaining * 1.7))
      return true
    }
  }
}
