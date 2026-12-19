import CoreGraphics
import Foundation

struct Surface: Equatable {
  let id: Int
  let frame: CGRect
  var collects = true
}

struct Ledge {
  var paintBounds: CGRect {
    CGRect(x: range.lowerBound - 1, y: y - 18, width: range.upperBound - range.lowerBound + 2, height: 66)
  }
  let id: Int
  let y: CGFloat
  let range: Range<CGFloat>
  let ceiling: CGFloat
}

struct Drift {
  static let step: CGFloat = 4
  var heights: [CGFloat] = []
  private var ice: [CGFloat] = []
  var hasIce: Bool { ice.contains { $0 > 0.02 } }
  func iceProgress(_ x: CGFloat) -> CGFloat {
    let i = Int(x / Self.step)
    return ice.indices.contains(i) ? ice[i] : 0
  }
  static func capacity(_ index: Int) -> CGFloat {
    let t = CGFloat(index)
    return 12 + 2.5 * sin(t * 0.18) + 1.5 * cos(t * 0.39)
  }

  // Normalize each sample by its own capacity. A tall bump or a single
  // fast-growing icicle shouldn't start work on a nearly bare window.
  func coverage(_ range: Range<CGFloat>) -> CGFloat {
    let a = max(0, Int(ceil(range.lowerBound / Self.step)))
    let b = min(heights.count, Int(ceil(range.upperBound / Self.step)))
    guard b > a else { return 0 }
    var total: CGFloat = 0
    for i in a..<b { total += heights[i] / Self.capacity(i) }
    return total / CGFloat(b - a)
  }

  mutating func clear(_ range: Range<CGFloat>) {
    let a = max(0, Int(ceil(range.lowerBound / Self.step)))
    let b = min(heights.count, Int(ceil(range.upperBound / Self.step)))
    guard b > a else { return }
    for i in a..<b {
      heights[i] = 0
      ice[i] = 0
    }
  }
  mutating func resetSnow() { heights = Array(repeating: 0, count: heights.count) }
  mutating func resetIce() { ice = Array(repeating: 0, count: heights.count) }
  mutating func resize(_ width: CGFloat) {
    let n = Int(ceil(width / Self.step)) + 1

    if heights.count < n {
      ice += Array(repeating: 0, count: n - ice.count)
      heights += Array(repeating: 0, count: n - heights.count)
    }
  }
  func height(_ x: CGFloat) -> CGFloat {
    let p = max(0, x / Self.step)
    let i = Int(p)
    guard i + 1 < heights.count else { return heights.last ?? 0 }
    return heights[i] + (heights[i + 1] - heights[i]) * (p - CGFloat(i))
  }
  @discardableResult
  mutating func grow(_ range: Range<CGFloat>, seconds: CGFloat, iceDelta: CGFloat = 0) -> Bool {
    var changed = false
    let start = Int(ceil(range.lowerBound / Self.step))
    let end = min(heights.count, Int(ceil(range.upperBound / Self.step)))
    for i in start..<end {
      let limit = Self.capacity(i)
      if heights[i] >= limit && ice[i] >= 1 { continue }
      changed = true
      ice[i] = min(1, ice[i] + iceDelta)
      heights[i] = min(limit, heights[i] + seconds * limit / 900)
    }
    return changed
  }

  @discardableResult
  mutating func deposit(_ x: CGFloat, mass: CGFloat) -> Bool {
    var changed = false
    let center = Int((x / Self.step).rounded())
    for i in max(0, center - 5)...min(heights.count - 1, center + 5) {
      let d = CGFloat(i - center)
      let limit = Self.capacity(i)
      if heights[i] >= limit { continue }
      changed = true
      heights[i] = min(limit, heights[i] + mass * CGFloat(exp(-Double(d * d) / 8.0)))
    }
    return changed
  }
}

struct Flake {
  var x, y, radius, speed, phase: CGFloat
  // Integral of the wind and individual sway. Rendering and collisions use the same path.
  static func breeze(_ t: CGFloat) -> CGFloat {
    -24 / 0.36 * cos(t * 0.36) + 13 / 0.77 * sin(t * 0.77)
  }
  func sway(_ t: CGFloat) -> CGFloat { -11 / 1.35 * cos(t * 1.35 + phase) }

  func position(at t: CGFloat, from start: CGFloat, wind: Bool) -> CGPoint {
    let drift: CGFloat = wind ? Self.breeze(t) - Self.breeze(start) : 0
    return CGPoint(x: x + drift + sway(t) - sway(start), y: y + speed * (t - start))
  }
}

// Shared across displays. Only closed windows and deliberate movement clear snow.
struct Sweep {
  let drift: Drift
  let direction: CGFloat
  var strength: CGFloat = 1
}

final class SnowBank {
  private(set) var sweeps: [Int: Sweep] = [:]
  var drifts: [Int: Drift] = [:]
  private var trail: [Int: [(Double, CGPoint)]] = [:]

  func observe(_ windows: [Surface], live: Set<Int>, now: Double) {
    sweeps.removeAll(keepingCapacity: true)
    for id in drifts.keys where !live.contains(id) { drifts[id] = nil }
    let visible = Set(windows.map(\.id))
    trail = trail.filter { visible.contains($0.key) }
    for w in windows where w.collects {
      let p = w.frame.origin
      var points = (trail[w.id] ?? []).filter { now - $0.0 <= 1.15 }
      if points.last?.1 != p {
        points.append((now, p))
      } else if points.count == 1 {
        points[0].0 = now
      }
      var distance: CGFloat = 0
      for (a, b) in zip(points, points.dropFirst()) {
        distance += hypot(a.1.x - b.1.x, a.1.y - b.1.y)
      }
      let first = points[0].1
      let straight = hypot(first.x - p.x, first.y - p.y)
      if distance >= 360 || (distance >= 75 && distance - straight >= 45) {
        if let old = drifts[w.id], old.hasIce || old.heights.contains(where: { $0 > 0.12 }) {
          let dx = p.x - points[points.count - 2].1.x
          let dt = max(0.03, now - points[points.count - 2].0)
          let speed = hypot(dx, p.y - points[points.count - 2].1.y) / dt
          sweeps[w.id] = Sweep(
            drift: old, direction: dx < 0 ? 1 : -1, strength: min(1.7, max(0.55, speed / 650)))
        }
        drifts[w.id] = Drift()
        drifts[w.id]?.resize(w.frame.width)
        points = [(now, p)]
      }
      trail[w.id] = points
    }
  }
}

final class Snow {
  let size: CGSize
  private(set) var surfaces: [Surface] = []
  private(set) var ledges: [Ledge] = []
  let bank: SnowBank
  var snowDuration: CGFloat = 900
  private var growth: CGFloat = 0
  private var batchTime: CGFloat = 0
  var batchSlowGrowth = false
  var displayScale: CGFloat = 2
  private(set) var changedEdges: [Ledge] = []
  private var deposited = Set<Int>()
  func resetSnow() {
    growth = 0
    for id in bank.drifts.keys { bank.drifts[id]?.resetSnow() }
  }
  var iceDuration: CGFloat = 600
  private var iceDelta: CGFloat = 0
  func resetIce() {
    iceDelta = 0
    for id in bank.drifts.keys { bank.drifts[id]?.resetIce() }
  }
  var flakes: [Flake] = []
  var time: CGFloat = 0
  var wind = true
  init(_ size: CGSize, bank: SnowBank = SnowBank()) {
    self.size = size
    self.bank = bank
  }

  // Frames are front to back, with the origin at the display's top left.
  func update(_ windows: [Surface]) {
    guard surfaces != windows else { return }
    surfaces = windows
    ledges.removeAll(keepingCapacity: true)
    for (index, window) in windows.enumerated() {
      guard window.collects else { continue }
      let f = window.frame
      let y = f.minY
      guard y > 1, y <= size.height else { continue }
      let left = max(0, f.minX + 8)
      let right = min(size.width, f.maxX - 8)
      guard right > left else { continue }
      bank.drifts[window.id, default: Drift()].resize(f.width)
      // Split the edge wherever a foreground window covers or overhangs it.
      let blockers = windows[..<index].map(\.frame).filter {
        $0.minY <= y && $0.maxY > y - 17 && $0.maxX > left && $0.minX < right
      }
      var cuts = [left, right]
      for b in blockers { cuts += [max(left, b.minX), min(right, b.maxX)] }
      cuts.sort()
      for (a, b) in zip(cuts, cuts.dropFirst()) where b > a {
        let ceiling = blockers.filter { $0.minX < b && $0.maxX > a }.map(\.maxY).max() ?? 0
        if ceiling < y {
          ledges.append(Ledge(id: window.id, y: y, range: a..<b, ceiling: ceiling))
        }
      }
    }
    ledges.sort { $0.y < $1.y }
  }

  func density(_ level: Int) {
    let count = Int(size.width * size.height / [12000, 5900, 2900][level])
    if flakes.count > count { flakes.removeLast(flakes.count - count) }
    while flakes.count < count { flakes.append(spawn(initial: true)) }
  }

  private func spawn(initial: Bool = false) -> Flake {
    let depth = CGFloat.random(in: 0...1)
    return Flake(
      x: .random(in: 0...size.width),
      y: initial ? .random(in: 0...size.height) : -5,
      radius: 0.9 + depth * 2, speed: 28 + depth * 54,
      phase: .random(in: 0...6.28))
  }

  @discardableResult
  func tick(_ dt: CGFloat, simulateFlakes: Bool = true) -> Bool {
    let previousTime = time
    var grew = false
    time += dt
    batchTime += dt
    growth += dt * 900 / snowDuration
    iceDelta += dt / iceDuration
    // Keep slow batches below 0.2 physical pixels at a 45-point ice length.
    let slow = min(snowDuration / 17, iceDuration / 45) * 0.2 / max(1, displayScale)
    let interval: CGFloat = batchSlowGrowth ? min(8, max(0.5, slow)) : 0.5
    if batchTime >= interval || growth >= 4.5 || iceDelta >= 0.005 {
      changedEdges.removeAll(keepingCapacity: true)
      for edge in ledges {
        guard let f = surfaces.first(where: { $0.id == edge.id })?.frame else { continue }
        let range = (edge.range.lowerBound - f.minX)..<(edge.range.upperBound - f.minX)
        let growing = bank.drifts[edge.id]?.grow(range, seconds: growth, iceDelta: iceDelta)
        if growing == true || deposited.contains(edge.id) { changedEdges.append(edge) }
      }
      deposited.removeAll(keepingCapacity: true)
      grew = !changedEdges.isEmpty
      batchTime = 0
      growth = 0
      iceDelta = 0
    }
    guard simulateFlakes else { return grew }
    let breeze = wind ? Flake.breeze(time) - Flake.breeze(previousTime) : 0
    for i in flakes.indices {
      var p = flakes[i]
      let previous = p.y + p.radius
      p.y += p.speed * dt
      p.x += breeze + p.sway(time) - p.sway(previousTime)
      if p.x < 0 { p.x += size.width }
      if p.x >= size.width { p.x -= size.width }
      var landed = false
      for edge in ledges {
        if edge.y > p.y + p.radius + 17 { break }
        guard previous <= edge.y, edge.range.contains(p.x),
          let w = surfaces.first(where: { $0.id == edge.id })
        else { continue }
        let x = p.x - w.frame.minX
        let top = max(edge.ceiling, edge.y - (bank.drifts[edge.id]?.height(x) ?? 0))
        if previous <= top && p.y + p.radius >= top {
          if bank.drifts[edge.id]?.deposit(x, mass: 0.004 * p.radius * min(1, 900 / snowDuration)) == true {
            deposited.insert(edge.id)
          }
          landed = true
          break
        }
      }
      flakes[i] = landed || p.y > size.height + 5 ? spawn() : p
    }
    return grew
  }
}

// Coordinates increase downwards. Solve for the instant each clump hits the floor.
struct Flight {
  let start: CGPoint
  let end: CGPoint
  let lift, gravity, duration: CGFloat
  init(start: CGPoint, end: CGPoint, lift: CGFloat, gravity: CGFloat) {
    self.start = start
    self.end = end
    self.lift = lift
    self.gravity = gravity
    duration = (lift + sqrt(lift * lift + 2 * gravity * max(0, end.y - start.y))) / gravity
  }

  func position(_ seconds: CGFloat) -> CGPoint {
    let t = min(duration, max(0, seconds))
    let u = t / duration
    return CGPoint(
      x: start.x + (end.x - start.x) * u * (1.35 - 0.35 * u),
      y: start.y - lift * t + 0.5 * gravity * t * t)
  }
}
