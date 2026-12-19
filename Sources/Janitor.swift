import AppKit

// Window-relative coordinates keep the broom on the same patch during a drag.
final class Janitor {
  enum Pose: Int {
    case sweeping, leaning, drinking, kazachok, wave, hakken
    var duration: CGFloat {
      switch self {
      case .sweeping: return 0.5
      case .leaning: return 2.6
      case .drinking: return 4.6
      case .kazachok: return 4
      case .wave: return 4.8
      case .hakken: return Hakken.duration
      }
    }
    var dancing: Bool { self == .kazachok || self == .wave || self == .hakken }
  }
  struct Job {
    let id: Int
    var next: CGFloat
    var end: CGFloat
  }
  struct Stroke {
    let edge: Ledge
    let frame: CGRect
    let sweep: Sweep
  }
  static let stride: CGFloat = 28
  struct Settings {
    var speed: CGFloat = 1
    var restInterval: CGFloat = 15
    var threshold: CGFloat = 0.5
  }
  var settings = Settings() {
    didSet {
      if settings.restInterval != oldValue.restInterval {
        worked = 0
        if settings.restInterval == 0 && pose != .sweeping {
          pose = .sweeping
          phase = 0
        }
      }
    }
  }
  private(set) var job: Job?
  private(set) var pose: Pose = .sweeping
  private(set) var phase: CGFloat = 0
  private(set) var feet = CGPoint.zero
  private(set) var scale: CGFloat = 1
  private var worked: CGFloat = 0
  private let breaks: [Pose] = [.kazachok, .wave, .hakken, .leaning, .drinking]
  private var remainingBreaks: [Pose] = []
  private var lastBreak: Pose?

  private func nextBreak() -> Pose {
    if remainingBreaks.isEmpty { remainingBreaks = breaks }
    // Only the first draw of a new round can match the preceding break.
    let choices = remainingBreaks.indices.filter { remainingBreaks[$0] != lastBreak }
    let selected = remainingBreaks.remove(at: choices.randomElement()!)
    lastBreak = selected
    return selected
  }

  private var cooldown: CGFloat = 0
  private var served: [Int: Int] = [:]
  private var turn = 0
  private var seatOffset: CGFloat = 0
  // Remaining work is relative to each window, independent of temporary occluders.
  private var pending: [Int: [Range<CGFloat>]] = [:]
  private var widths: [Int: CGFloat] = [:]
  private var linger: CGFloat = 0
  var dirtyRect: CGRect? {
    guard job != nil else { return nil }
    return CGRect(x: feet.x - 48, y: feet.y - 69, width: 96, height: 95)
  }
  func stop() {
    pending.removeAll()
    widths.removeAll()
    idle()
  }

  func cancel(_ id: Int) {
    pending[id] = nil
    widths[id] = nil
    if job?.id == id { idle() }
  }

  private func idle() {
    job = nil
    pose = .sweeping
    phase = 0
    cooldown = 0
    linger = 0
  }

  // Keep the seat relative to the stroke, even if the window moves
  // or the next uncleaned section is on the other side of a gap.
  private func pausePosition(on frame: CGRect, workArea: CGRect) {
    scale = min(1, max(0, frame.minY - workArea.minY) / (pose == .hakken ? 67 : pose.dancing ? 59 : 49))
    feet = CGPoint(x: frame.minX + seatOffset, y: frame.minY)
  }

  // Subtract only the interval actually reached by the broom.
  private func completed(_ interval: Range<CGFloat>, id: Int) {
    var rest: [Range<CGFloat>] = []
    for r in pending[id] ?? [] {
      if !r.overlaps(interval) {
        rest.append(r)
        continue
      }
      if r.lowerBound < interval.lowerBound { rest.append(r.lowerBound..<interval.lowerBound) }
      if r.upperBound > interval.upperBound { rest.append(interval.upperBound..<r.upperBound) }
    }
    pending[id] = rest
  }

  private func route(_ id: Int, snow: Snow, frame: CGRect, workArea: CGRect) -> (Job, Ledge)? {
    let right = frame.width - 8
    if let old = widths[id], right > old {
      pending[id, default: []].append(old..<right)
    }
    widths[id] = right
    let spans = (pending[id] ?? []).compactMap { r -> Range<CGFloat>? in
      guard r.lowerBound < right else { return nil }
      return r.lowerBound..<min(r.upperBound, right)
    }
    pending[id] = spans
    let visible = snow.ledges.filter {
      $0.id == id && $0.y - max($0.ceiling, workArea.minY) >= 23
    }.sorted { $0.range.lowerBound < $1.range.lowerBound }
    for r in spans {
      for edge in visible {
        let a = max(r.lowerBound, edge.range.lowerBound - frame.minX)
        let b = min(r.upperBound, edge.range.upperBound - frame.minX)
        if b - a > 0.001 { return (Job(id: id, next: a, end: b), edge) }
      }
    }
    return nil
  }

  func advance(_ dt: CGFloat, snow: Snow, workArea: CGRect) -> Stroke? {
    if cooldown > 0 {
      cooldown -= dt
      return nil
    }
    if linger > 0 {
      linger -= dt
      if linger <= 0 {
        idle()
        cooldown = 0.5
      }
      return nil
    }
    if job == nil {
      served = served.filter { snow.bank.drifts[$0.key] != nil }
      for id in Array(pending.keys) where snow.bank.drifts[id] == nil { cancel(id) }
      // Interrupted work keeps its progress but shares the same queue.
      // Issue a turn number independently of the display's animation time.
      let candidates = snow.surfaces.filter { $0.collects }.sorted {
        (served[$0.id] ?? 0) < (served[$1.id] ?? 0)
      }
      for w in candidates {
        var next: Job?
        if pending[w.id] != nil {
          next = route(w.id, snow: snow, frame: w.frame, workArea: workArea)?.0
        }
        if next == nil {
          guard let drift = snow.bank.drifts[w.id],
            snow.ledges.contains(where: { edge in
              guard edge.id == w.id, edge.y - max(edge.ceiling, workArea.minY) >= 23,
                edge.range.upperBound - edge.range.lowerBound >= 24
              else { return false }
              return drift.coverage(
                (edge.range.lowerBound - w.frame.minX)..<(edge.range.upperBound - w.frame.minX))
                + 0.000001 >= settings.threshold
            })
          else { continue }
          pending[w.id] = [8..<(w.frame.width - 8)]
          widths[w.id] = w.frame.width - 8
          next = route(w.id, snow: snow, frame: w.frame, workArea: workArea)?.0
        }
        if let next {
          job = next
          turn += 1
          served[w.id] = turn
          break
        }
      }
      if job == nil {
        cooldown = 0.25
        return nil
      }
    }
    guard let id = job?.id,
      let frame = snow.surfaces.first(where: { $0.id == id })?.frame,
      snow.bank.drifts[id] != nil,
      let (active, edge) = route(id, snow: snow, frame: frame, workArea: workArea)
    else {
      idle()
      return nil
    }
    job = active
    let clearance = edge.y - max(edge.ceiling, workArea.minY)
    let start = frame.minX + active.next
    let width = min(Self.stride, active.end - active.next)
    scale = min(1, clearance / 57)
    feet = CGPoint(x: max(edge.range.lowerBound + 7, start - 13 * scale + phase * width), y: edge.y)
    if pose != .sweeping && phase >= 1 {
      pose = .sweeping
      phase = 0
      feet.x = max(edge.range.lowerBound + 7, start - 13 * scale)
    }
    if pose != .sweeping {
      phase = min(1, phase + dt / pose.duration)
      if pose == .drinking || pose.dancing {
        pausePosition(on: frame, workArea: workArea)
      } else {
        feet.x = max(edge.range.lowerBound + 7, start - 13 * scale)
      }

      return nil
    }
    worked += dt
    phase += dt * settings.speed / 0.5
    guard phase >= 1 else { return nil }
    phase -= 1

    guard let drift = snow.bank.drifts[active.id] else { return nil }
    let end = min(active.end, active.next + Self.stride)
    let patch = Ledge(
      id: active.id, y: edge.y, range: start..<(frame.minX + end), ceiling: edge.ceiling)
    snow.bank.drifts[active.id]?.clear(active.next..<end)
    completed(active.next..<end, id: id)
    job?.next = end
    if pending[id]?.isEmpty == true {
      pending[id] = nil
      widths[id] = nil
      feet.x = frame.minX + end - 7 * scale
      linger = 0.32
    } else if route(id, snow: snow, frame: frame, workArea: workArea) == nil {
      idle()
    } else if settings.restInterval > 0 && worked >= settings.restInterval {
      pose = nextBreak()
      if pose == .drinking || pose.dancing {
        seatOffset = (active.next + end) / 2
        pausePosition(on: frame, workArea: workArea)
      }
      phase = 0
      worked = 0
    }
    return Stroke(
      edge: patch, frame: frame, sweep: Sweep(drift: drift, direction: 1, strength: 0.9))
  }
}

extension Janitor {
  // Local coordinates are in points, with the boot soles at y = 0.
  func draw(_ c: CGContext, windows: [Surface], sweepPhase: CGFloat? = nil) {
    guard let anchor = job?.id else { return }
    c.saveGState()
    defer { c.restoreGState() }
    let seated = pose == .drinking
    let resting = pose == .leaning
    let dancing = pose.dancing
    for w in windows.prefix(while: { $0.id != anchor })
    where w.frame.intersects(c.boundingBoxOfClipPath) {
      c.addRect(c.boundingBoxOfClipPath)
      c.addRect(w.frame)
      c.clip(using: .evenOdd)
    }
    c.translateBy(x: feet.x, y: feet.y)
    c.scaleBy(x: pose == .hakken ? -scale : scale, y: scale)
    c.setLineCap(.round)
    c.setLineJoin(.round)
    func color(_ rgb: Int) -> CGColor {
      CGColor(
        red: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
        blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
    let ink = 0x15243B
    let navy = 0x23577B
    let orange = 0xF57625
    let yellow = 0xFFE178
    let skin = 0xFFBD88
    let white = 0xF7FDFF
    func shape(_ path: CGPath, _ fill: Int, _ stroke: CGFloat = 1.15) {
      c.addPath(path)
      c.setFillColor(color(fill))
      c.setStrokeColor(color(ink))
      c.setLineWidth(stroke)
      c.drawPath(using: stroke > 0 ? .fillStroke : .fill)
    }
    func oval(
      _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ fill: Int, _ stroke: CGFloat = 1.15
    ) {
      shape(
        CGPath(ellipseIn: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h), transform: nil),
        fill, stroke)
    }
    func rect(
      _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ fill: Int,
      _ stroke: CGFloat = 1.15
    ) {
      shape(
        CGPath(
          roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r,
          transform: nil), fill, stroke)
    }
    func line(_ a: CGFloat, _ b: CGFloat, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ fill: Int)
    {
      c.setStrokeColor(color(fill))
      c.setLineWidth(width)
      c.move(to: CGPoint(x: a, y: b))
      c.addLine(to: CGPoint(x: x, y: y))
      c.strokePath()
    }
    func limb(_ x: CGFloat, _ y: CGFloat, _ u: CGFloat, _ v: CGFloat, _ fill: Int) {
      line(x, y, u, v, 6.6, ink)
      line(x, y, u, v, 4.4, fill)
    }
    let walk = pose == .sweeping
    let phase = sweepPhase ?? self.phase
    let beat = phase * 2 * CGFloat.pi
    let step = walk ? sin(beat) : 0
    let breath = walk ? -abs(step) * 1.3 : sin(beat * 2) * 0.9
    let brush = walk ? 0.5 + 0.5 * cos(beat) : 0
    let envelope = min(1, min(phase, 1 - phase) * 10)
    let kick: CGFloat = pose == .kazachok ? sin(beat * 4) * envelope : 0
    let sway: CGFloat = pose == .wave ? sin(beat * 2) * envelope : 0
    let rave = pose == .hakken
    let dance = rave ? Hakken(phase) : nil
    let hop = dance?.bounce ?? 0
    let bend: CGFloat = rave ? 0 : dancing ? -kick * 3 + sway * 3 : resting ? 5 : seated ? -1 : 1 + brush * 2
    let hip: CGFloat
    if let dance {
      hip = dance.hip
    } else if pose == .kazachok {
      hip = -14 + envelope * 3.5 + 4 * abs(kick) - 2 * envelope * pow(cos(beat * 4), 8)
    } else {
      hip = seated ? -4 : -14 + breath + abs(sway) * 2
    }
    let raise = seated ? min(1, max(0, min((phase - 0.13) * 4, (0.85 - phase) * 4))) : 0
    if seated {
      c.setFillColor(CGColor(gray: 0, alpha: 0.22))
      c.fillEllipse(in: CGRect(x: -11, y: -1, width: 23, height: 3))
    }
    // Boots and knees
    for side: CGFloat in [-1, 1] {
      if let dance {
        let j = side > 0 ? 4 : 9
        let v = dance.v
        let root = side * 0.85 + dance.shift
        let x = root + v[j], y = v[j+1]
        let dx = x-root, dy = y-1-hip
        let length = hypot(dx,dy)
        let offset = sqrt(max(0,11*11-length*length/4))/max(1,length)
        let kx = root + (dx/2+dy*offset)*0.36 + v[j+3]*0.64
        let ky = (hip+dy/2-dx*offset)*0.36 + v[j+4]*0.64
        let denim = side < 0 ? 0x193B59 : 0x36739A
        limb(root, hip, kx, ky, denim)
        limb(kx, ky, x, y - 1, denim)
        c.saveGState()
        c.translateBy(x: x, y: y)
        c.rotate(by: v[j+2])
        rect(-3, -3, 10, 5, 1.7, ink, 0)
        line(-2, 1, 5.7, 1, 1, side < 0 ? 0x648097 : 0xB3CDDA)
        c.restoreGState()
        continue
      }
      let reach = max(0, side * kick)
      let x: CGFloat =
        seated ? 7 + side * 5 : dancing ? side * (5 + reach * 15) : side * (4 + step * 6)
      let y: CGFloat =
        seated
        ? 8 + side * sin(beat * 2) : -2 - max(0, side * cos(beat)) * 3 * (walk ? 1 : 0) - reach * 7
      let knee = seated ? x : dancing ? side * (6 + reach * 5) : x * 0.55 + 2
      let kneeY = dancing ? hip + 5 - 8 * reach - abs(kick) * 2 : hip + 5
      limb(side * 3, hip, knee, kneeY, navy)
      limb(knee, kneeY, x, y - 1, navy)
      c.saveGState()
      c.translateBy(x: x, y: y)
      if dancing {
        c.scaleBy(x: side, y: 1)
        c.rotate(by: -reach * 0.9)
      }
      rect(-3, -2, 9, 4, 1.8, ink)
      line(-1, -1, 1, -1, 1, 0x7094A6)
      c.restoreGState()
    }
    // Broom handle, copper binding and straw
    let bx: CGFloat = dancing ? -32 : seated ? -23 : resting ? 14 : 11 + brush * 13
    let by: CGFloat =
      dancing ? -1 : seated ? 7 : resting ? -1 : -1 - 5 * max(0, sin(beat)) + brush * 2
    let top: CGFloat = dancing ? -28 : seated ? -12 : resting ? 14 : -4 + brush * 4
    let ty: CGFloat = dancing ? -39 : seated ? -31 : -36
    line(top, ty, bx, by - 5, 3.8, ink)
    line(top, ty, bx, by - 5, 2, 0xD68D44)
    for i in -3...3 {
      let d = CGFloat(i)
      line(bx - 2 + d * 0.5, by - 9, bx + d * 1.65, by, 2.4, 0x814722)
      line(
        bx - 2 + d * 0.5, by - 9, bx + d * 1.65, by, 1.35, i.isMultiple(of: 2) ? yellow : 0xE99938)
    }
    line(bx - 5, by - 7, bx + 1, by - 7, 2.3, 0xBC3F27)
    // Padded jacket, reflective stripe and scarf
    let shoulder = hip - 12
    func pumpArm(near: Bool) {
      guard let dance else { return }
      let sx: CGFloat = near ? -2 : 3
      let j = near ? 14 : 18
      let v = dance.v
      let ex = sx + v[j], ey = shoulder + v[j+1]
      let fx = sx + v[j+2], fy = shoulder + v[j+3]
      let sleeve = near ? orange : 0xB34C1C
      limb(sx, shoulder, ex, ey, sleeve)
      limb(ex, ey, fx, fy, sleeve)
      oval(fx, fy, 7, 6, near ? navy : 0x193B59)
    }
    if let dance {
      c.translateBy(x: dance.shift, y: hip)
      c.rotate(by: dance.lean)
      c.translateBy(x: 0, y: -hip)
      pumpArm(near: false)
      rect(-7, shoulder - 3, 15, 17, 5, orange)
      rect(-7, hip - 3, 15, 3, 1, yellow, 0)
      line(-5, shoulder - 2, -15, shoulder + 2 - 3 * hop, 4, 0xC63435)
      rect(-8, shoulder - 5, 17, 5, 2, 0xDF4031)
    } else {
      rect(bend - 10, shoulder - 3, 19, 19, 5, orange)
      rect(bend - 9, hip - 3, 17, 3, 0.6, yellow, 0)
      line(bend + 4, shoulder, bend + 4, hip + 2, 1.1, ink)
      line(bend - 7, shoulder - 1, bend - 15, shoulder + 3 + step * 2, 4, 0xC63435)
      rect(bend - 10, shoulder - 5, 20, 5, 2, 0xDF4031)
    }
    // A fur-lined ushanka. Its ear flaps follow the head with a short lag.
    let hx = bend + (dancing ? 0 : 1) + (resting ? 3 : 0)
    let hy = shoulder - 11 + (resting ? 2 : 0)
    c.saveGState()
    c.translateBy(x: hx, y: hy)
    c.rotate(by: -kick * 0.14 + sway * 0.18 + (dance.map { $0.v[3] - $0.lean * 0.7 } ?? 0))
    let fur = 0xAA8C70
    let leather = 0x5F4337
    rect(-10, -15, 20, 13, 5, leather)
    line(-5, -13, 4, -13, 1, 0x906953)
    oval(0, 0, 18, 17, skin)
    for side: CGFloat in [-1, 1] {
      if (!dancing || rave) && side > 0 { continue }
      c.saveGState()
      c.translateBy(x: side * 9, y: -6)
      c.rotate(by: side * (-0.13 - abs(kick) * 0.24) + sway * 0.17)
      line(0, 9, 0, 14, 1.2, leather)
      oval(0, 14, 2.1, 2.5, leather, 0.5)
      rect(-3.3, -1, 6.6, 12, 2.7, leather)
      rect(-2.2, 0, 4.4, 9.5, 2, fur, 0)
      c.restoreGState()
    }
    rect(-10.8, -11.5, 21.6, 8, 2.8, fur)
    for i in -3...3 {
      let x = CGFloat(i) * 2.65
      line(x - 0.8, -9.6, x, -8.5, 1.2, 0xD6BCA0)
      line(x, -6.2, x + 0.6, -7.2, 1.1, 0x826550)
    }
    if dancing && !rave {
      for side: CGFloat in [-1, 1] {
        oval(side * 3.4, -1, 2.2, 2.7, ink, 0)
        oval(side * 5, 2.3, 3.8, 2.5, 0xF28E6C, 0)
        oval(side * 2.2, 4, 5.7, 3.1, 0x713C29, 0)
      }
      oval(0, 1.4, 4.6, 3.3, 0xFA8961, 0.6)
    } else {
      oval(8, 1, 6, 4.5, 0xFA8961, 0.7)
      if resting || raise > 0.8 {
        line(3, -1, 6, -1, 1.3, ink)
      } else {
        oval(4, -1, 2.4, 3.2, ink, 0)
      }
      oval(5, 4, 9, 3.6, 0x713C29, 0)
    }
    c.restoreGState()
    if pose == .kazachok {
      for side: CGFloat in [-1, 1] {
        let elbow = bend + side * 10
        limb(bend + side * 6, shoulder, elbow, shoulder + 7, orange)
        limb(elbow, shoulder + 7, bend - side * 4, shoulder + 4 + side, orange)
        oval(bend - side * 5, shoulder + 4 + side, 6, 5.5, navy)
      }
    } else if rave {
      pumpArm(near: true)
    } else if pose == .wave {
      // The crest travels from wrist to elbow to shoulder and back.
      let crest = -3.4 * cos(2 * beat)
      func lift(_ joint: CGFloat) -> CGFloat {
        let d = joint - crest
        return envelope * (11 * exp(-d * d / 1.35) - 2)
      }
      for side: CGFloat in [-1, 1] {
        let sx = bend + side * 7
        let sy = shoulder - lift(side)
        let ex = sx + side * 8
        let ey = shoulder + 3 - lift(2 * side)
        let wx = ex + side * 7
        let wy = shoulder + 3 - lift(3 * side)
        limb(bend + side * 5, shoulder + 2, sx, sy, orange)
        limb(sx, sy, ex, ey, orange)
        limb(ex, ey, wx, wy, orange)
        let angle = atan2(wy - ey, abs(wx - ex))
        oval(wx + side * 2 * cos(angle), wy + 3 * sin(angle), 6.5, 6, navy)
      }
    } else if seated {
      let handX = hx + 17 - 7 * raise
      let handY = hip - 4 - 8 * raise
      limb(bend - 5, shoulder, bend + 2, hip - 2, orange)
      limb(bend + 2, hip - 2, handX, handY, orange)
      oval(handX, handY, 7, 6, navy)
      c.saveGState()
      c.translateBy(x: handX + 3, y: handY - 2)
      c.rotate(by: -raise * 0.83)
      rect(-3, -6, 7, 9, 1, 0xCEEEFA)
      rect(-2, -3, 5, 5, 0.6, 0xB75A17, 0)
      line(-2, -5, -2, 0, 1, white)
      c.restoreGState()
    } else {
      for i: CGFloat in [0.26, 0.64] {
        let x = top + (bx - top) * i
        let y = ty + (by - 5 - ty) * i
        let elbow = resting ? 5 : x * 0.4 - 2
        let ey = resting ? shoulder + 2 : shoulder + 7
        limb(bend - 6, shoulder, elbow, ey, orange)
        limb(elbow, ey, x, y, orange)
        oval(x, y, 6, 6, navy)
      }
    }
  }
}
