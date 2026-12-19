import AppKit
import CoreGraphics
import Foundation

let snow = Snow(CGSize(width: 1000, height: 800))
func window(_ id: Int, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat) -> Surface {
  Surface(id: id, frame: CGRect(x: x, y: y, width: width, height: 300))
}
let back = window(1, 100, 200, 600)
snow.update([window(2, 300, 100, 200), back])
assert(snow.ledges.filter { $0.id == 1 }.map(\.range) == [108..<300, 500..<692])
snow.wind = false
func drop(_ x: CGFloat) {
  snow.flakes = [Flake(x: x, y: 195, radius: 2, speed: 60, phase: 0)]
  snow.tick(0.06)
}
drop(400)
assert(snow.bank.drifts[1]!.height(300) == 0)
drop(200)
assert(snow.bank.drifts[1]!.height(100) > 0)
snow.update([window(1, 20, 350, 400)])
assert(snow.bank.drifts[1]!.height(100) > 0)
let bank = snow.bank
bank.observe([back], live: [1, 2], now: 0)
bank.observe([window(1, 145, 200, 600)], live: [1, 2], now: 0.2)
assert(bank.drifts[1]!.height(100) > 0)
bank.observe([back], live: [1, 2], now: 0.4)
assert(snow.bank.drifts[1]!.height(100) == 0)
snow.update([window(2, 50, -105, 400), back])
assert(snow.ledges.first!.ceiling == 195)
snow.update([])
bank.observe([], live: [1], now: 1)
assert(bank.drifts[1] != nil && bank.drifts[2] == nil)
snow.update([back])
for _ in 0..<1200 { snow.tick(0.05) }
let height = bank.drifts[1]!.height(100)
assert(height > 0.4 && height < 2)
bank.observe([back], live: [1], now: 61)
bank.observe([window(1, 500, 200, 600)], live: [1], now: 61.5)
assert(bank.drifts[1]!.height(100) == 0)
assert(bank.sweeps[1]!.direction == -1)
assert(bank.sweeps[1]!.drift.height(100) == height)
bank.observe([], live: [], now: 62)
assert(bank.sweeps.isEmpty)
let flight = Flight(
  start: CGPoint(x: 150, y: 200), end: CGPoint(x: 40, y: 800), lift: 90, gravity: 1400)
assert(flight.position(-1) == flight.start)
assert(flight.position(0.05).y < flight.start.y)
assert(abs(flight.position(flight.duration).y - 800) < 0.001)
assert(abs(flight.position(5).x - 40) < 0.001)
assert(bank.drifts.isEmpty)
print("Snow tests passed")

let parent = CALayer()
parent.bounds = CGRect(x: 0, y: 0, width: 1000, height: 800)
let fall = Snowfall(
  edge: snow.ledges.first!, frame: back.frame,
  sweep: Sweep(
    drift: {
      var d = Drift()
      d.resize(600)
      d.grow(8..<592, seconds: 850)
      return d
    }(), direction: 1), parent: parent)
let mounds = fall.group.sublayers!.compactMap { $0 as? CAGradientLayer }
assert(mounds.count == 2 && mounds.allSatisfy { $0.opacity == 0 })
assert(fall.advance(0.1))
assert(fall.group.sublayers!.count > 20)
assert(fall.advance(2.5))
assert(mounds.allSatisfy { $0.opacity == 1 && $0.position.y == 800 })
assert(mounds.allSatisfy { ($0.mask as! CAShapeLayer).path!.boundingBoxOfPath.height > 4 })
assert(Ice.length(progress: 1, seed: 0) == 43)
assert(fall.advance(5.7))
assert(mounds.allSatisfy { $0.opacity < 1 && $0.opacity > 0 })
assert(!fall.advance(4))
assert(parent.sublayers?.isEmpty ?? true)
print("Sweep animation passed")

for height: CGFloat in [800, 1080, 1440, 2160] {
  parent.bounds.size.height = height
  var drift = Drift()
  drift.resize(600)
  drift.grow(8..<592, seconds: 900)
  let effect = Snowfall(
    edge: snow.ledges.first!, frame: back.frame, sweep: Sweep(drift: drift, direction: -1),
    parent: parent)
  let chunks = effect.group.sublayers!.filter { !($0 is CAGradientLayer) && $0.bounds.height > 4 }
  assert(!chunks.isEmpty)
  for _ in 0..<120 {
    assert(effect.advance(0.033))
  }
  assert(chunks.allSatisfy { $0.position.y == height })
  assert(effect.group.sublayers!.allSatisfy { $0.position.y == height })
  assert(!effect.advance(12))
}
assert(Ice.length(progress: 0, seed: 1) == 0)
assert(Ice.length(progress: 0.2, seed: 2) < Ice.length(progress: 1, seed: 2))

let frost = Frost()
frost.configure(parent, enabled: true, time: 0)
assert(parent.sublayers?.count == 1)
frost.advance(to: 5400)
let field = frost.map!
let midRow = field.height / 2 * field.width
let arrivals = field.arrival[midRow..<(midRow + field.width)]
assert(arrivals.max()! - arrivals.min()! > 0.1)
assert(field.arrival.min() == 0 && abs(field.arrival.max()! - 1) < 0.001)
assert(parent.sublayers!.first!.mask!.contents != nil)
assert(frost.progress == 0.5)
frost.duration = 15
frost.advance(to: 5403)
assert(abs(frost.progress - 0.7) < 0.0001)
frost.reset(at: 5403)
assert(frost.progress == 0)
frost.advance(to: 5418)
assert(frost.progress == 1)
frost.configure(parent, enabled: false, time: 5418)

let demo = Snow(CGSize(width: 1000, height: 800))
demo.update([back])
demo.iceDuration = 15
for _ in 0..<150 { demo.tick(0.05) }
let half = demo.bank.drifts[1]!.iceProgress(180)
assert(abs(half - 0.5) < 0.01)
demo.iceDuration = 600
for _ in 0..<100 { demo.tick(0.05) }
assert(abs(demo.bank.drifts[1]!.iceProgress(180) - half) < 0.01)
let snowHeight = demo.bank.drifts[1]!.height(180)
demo.resetIce()
assert(demo.bank.drifts[1]!.iceProgress(180) == 0)
assert(demo.bank.drifts[1]!.height(180) == snowHeight)
demo.iceDuration = 15
for _ in 0..<302 { demo.tick(0.05) }
assert(demo.bank.drifts[1]!.iceProgress(180) == 1)
assert(demo.bank.drifts[1]!.height(180) < 1)
print("Independent growth and reset passed")
assert(parent.sublayers?.isEmpty ?? true)
demo.snowDuration = 15
demo.resetSnow()
assert(demo.bank.drifts[1]!.height(180) == 0)
assert(demo.bank.drifts[1]!.iceProgress(180) == 1)
for _ in 0..<150 { demo.tick(0.05) }
let midway = demo.bank.drifts[1]!.height(180)
demo.snowDuration = 10800
for _ in 0..<100 { demo.tick(0.05) }
assert(abs(demo.bank.drifts[1]!.height(180) - midway) < 0.02)
demo.snowDuration = 15
for _ in 0..<152 { demo.tick(0.05) }
let full = demo.bank.drifts[1]!.height(180)
assert(full > 8 && abs(midway / full - 0.5) < 0.01)
demo.bank.observe([back], live: [1], now: 0)
demo.bank.observe([window(1, 150, 200, 600)], live: [1], now: 0.2)
demo.bank.observe([back], live: [1], now: 0.4)
assert(demo.bank.sweeps[1]!.drift.height(180) == full)
assert(demo.bank.drifts[1]!.height(180) == 0)
for _ in 0..<302 { demo.tick(0.05) }
assert(demo.bank.drifts[1]!.height(180) == full)
print("15-second drift, shake and regrowth passed")
let lights = CALayer()
for bright in [false, true] {
  for pattern in Blink.Pattern.allCases {
    let settings = Blink(pattern: pattern)
    Lights.install(on: lights, in: parent.bounds, scale: 2, bright: bright, blink: settings)
    assert(lights.sublayers?.count == 4)
    let bulbs = lights.sublayers!.flatMap { $0.sublayers! }
    let pulses = bulbs.compactMap { $0.animation(forKey: "glow") as? CAKeyframeAnimation }
    if pattern == .steady {
      assert(pulses.isEmpty)
      continue
    }
    assert(pulses.count == bulbs.count)
    assert(pulses.allSatisfy { $0.beginTime == pulses[0].beginTime })
    if pattern == .alternating {
      for (i, pulse) in pulses.enumerated() {
        assert(pulse.timeOffset == (i.isMultiple(of: 2) ? 0 : pulse.duration / 2))
      }
    }
    if pattern == .wave { assert(pulses[1].timeOffset > pulses[2].timeOffset) }
    if pattern == .sparkle { assert(pulses[1].duration != pulses[2].duration) }
  }
}
for period in Blink.periods {
  for low in Blink.lows {
    let pulse = Blink(period: period, low: low).animation(index: 1, count: 80, start: 1)!
    assert(pulse.duration == period)
    assert((pulse.values![2] as! NSNumber).doubleValue == low)
  }
}
print("All garland modes, tempos and contrasts passed")

let frozen = Snow(CGSize(width: 1000, height: 800))
frozen.update([back])
frozen.snowDuration = 10800
frozen.iceDuration = 15
for _ in 0..<302 { frozen.tick(0.05) }
let frozenBank = frozen.bank
assert(frozenBank.drifts[1]!.heights.allSatisfy { $0 < 0.12 })
frozenBank.observe([back], live: [1], now: 0)
frozenBank.observe([window(1, 150, 200, 600)], live: [1], now: 0.2)
frozenBank.observe([back], live: [1], now: 0.4)
let oldIce = frozenBank.sweeps[1]!.drift
assert(!frozenBank.drifts[1]!.hasIce)
let spikes = Ice.spikes(edge: frozen.ledges[0], frame: back.frame, drift: oldIce, windows: [back])
assert(spikes.count > 10)
frozen.update([window(2, 300, 100, 200), back])
let visible = frozen.ledges.filter { $0.id == 1 }.flatMap {
  Ice.spikes(edge: $0, frame: back.frame, drift: oldIce, windows: frozen.surfaces)
}
assert(visible.count < spikes.count && visible.allSatisfy { !(300..<500).contains($0.center.x) })
for floor: CGFloat in [800, 1440, 2160] {
  let scene = CALayer()
  scene.bounds = CGRect(x: 0, y: 0, width: 1000, height: floor)
  let spike = spikes.max { $0.height < $1.height }!
  let fall = IceFall(spike: spike, direction: 1, parent: scene)
  assert(scene.sublayers!.first!.position == spike.center)
  assert(fall.advance(0.3))
  assert(scene.sublayers!.first!.position.y > spike.center.y)
  assert(!scene.sublayers!.first!.affineTransform().isIdentity)
  var bounced = false
  for _ in 0..<90 {
    assert(fall.advance(1.0 / 30))
    if scene.sublayers!.count > 1 && scene.sublayers!.contains(where: { $0.position.y < floor - 2 })
    {
      bounced = true
    }
  }
  assert(bounced && scene.sublayers!.count >= 5)
  assert(scene.sublayers!.allSatisfy { $0.position.y == floor })
  assert(fall.advance(3))
  assert(scene.sublayers!.allSatisfy { $0.affineTransform().d < 1 })
  assert(!fall.advance(7))
  assert(scene.sublayers?.isEmpty ?? true)
}
print("Ice-only shake, visibility, fracture, bounce and melting passed")

let overlap = Snow(CGSize(width: 1000, height: 800))
overlap.update([back])
overlap.bank.drifts[1]!.grow(8..<592, seconds: 900, iceDelta: 1)
let original = overlap.bank.drifts[1]!.height(300)
let cover = window(3, 50, 100, 750)
overlap.update([cover, back])
assert(!overlap.ledges.contains { $0.id == 1 })
overlap.update([back, cover])
assert(overlap.ledges.first { $0.id == 1 }!.range == 108..<692)
assert(overlap.bank.drifts[1]!.height(300) == original)
let panel = Surface(id: 4, frame: CGRect(x: 180, y: 185, width: 54, height: 25), collects: false)
overlap.update([panel, back])
assert(overlap.ledges.map(\.range) == [108..<180, 234..<692])
assert(overlap.bank.drifts[4] == nil)
print("Occlusion, reordering and restoration passed")

func pass(_ width: CGFloat) -> CGFloat {
  let area = CGRect(x: 0, y: 0, width: 4000, height: 800)
  let model = Snow(area.size)
  let worker = Janitor()
  if width > 2000 { worker.settings.restInterval = 9 }
  model.update([window(7, 100, 200, width)])
  model.bank.drifts[7]!.grow(8..<(width - 8), seconds: 900, iceDelta: 1)
  var elapsed: CGFloat = 0
  var rested = Set<String>()
  var cursor: CGFloat = 108
  var removed = 0
  while elapsed < 100 {
    let patch = worker.advance(0.05, snow: model, workArea: area)
    elapsed += 0.05
    if worker.pose != .sweeping {
      rested.insert(String(describing: worker.pose))
      if worker.pose == .drinking { assert(worker.feet.y == 200) }
      if patch == nil { assert(worker.job!.next == cursor - 100) }
    }
    if let patch {
      assert(patch.edge.range.lowerBound == cursor)
      cursor = patch.edge.range.upperBound
      removed +=
        Ice.spikes(
          edge: patch.edge, frame: patch.frame, drift: patch.sweep.drift, windows: model.surfaces
        ).count
      if cursor == 136 {
        assert(model.bank.drifts[7]!.height(20) == 0)
        assert(model.bank.drifts[7]!.height(150) > 0)
      }
    }
    if worker.job == nil { break }
  }
  assert(cursor == 100 + width - 8)
  assert(removed > 0)
  assert(!model.bank.drifts[7]!.hasIce)
  assert(model.bank.drifts[7]!.heights.allSatisfy { $0 == 0 })
  if width > 2000 { assert(rested == ["kazachok", "wave", "hakken", "leaning", "drinking"]) }
  return elapsed
}
let small = pass(240)
let large = pass(1200)
assert(small > 3 && large > small * 4)
print("Janitor passed", small, large, pass(3000))
let cleaner = Janitor()
let desk = CGRect(origin: .zero, size: overlap.size)
for _ in 0..<90 { _ = cleaner.advance(0.05, snow: overlap, workArea: desk) }
assert(overlap.bank.drifts[1]!.height(100) > 0)
overlap.update([cover, back])
_ = cleaner.advance(0.05, snow: overlap, workArea: desk)
assert(cleaner.job == nil)

func row(_ frame: CGRect, _ layer: Int, _ id: Int) -> [String: Any] {
  [
    kCGWindowLayer as String: layer, kCGWindowOwnerPID as String: Int32(40),
    kCGWindowNumber as String: id, kCGWindowBounds as String: frame.dictionaryRepresentation,
  ]
}
let monitor = CGRect(x: 0, y: 0, width: 2560, height: 1440)
let normal = row(back.frame, 0, 1)
let menuTracker = WindowTracker()
let menuScene = Snow(monitor.size)
let popup = row(CGRect(x: 200, y: 120, width: 150, height: 190), NSWindow.Level.popUpMenu.rawValue, 99)
func sampleMenu(_ rows: [[String: Any]], _ time: Double) {
  if let list = menuTracker.update(rows, bank: menuScene.bank, now: time, force: true,
                                    displays: [monitor], allWindows: { rows }) {
    menuScene.update(list)
  }
}
sampleMenu([normal], 0)
menuScene.bank.drifts[1]!.grow(8..<592, seconds: 900, iceDelta: 1)
let menuWorker = Janitor()
_ = menuWorker.advance(0.55, snow: menuScene, workArea: monitor)
let cursor = menuWorker.job!.next
let depths = menuScene.bank.drifts[1]!.heights
for (n, snapshot) in [[popup, normal], [popup], [popup], [normal]].enumerated() {
  sampleMenu(snapshot, Double(n + 1))
  _ = menuWorker.advance(0.05, snow: menuScene, workArea: monitor)
  assert(menuWorker.job?.next == cursor && menuScene.ledges.count == 1)
  assert(menuScene.bank.drifts[1]?.heights == depths && menuScene.bank.sweeps.isEmpty)
  assert(menuScene.bank.drifts[1]?.iceProgress(180) == 1)
}
sampleMenu([], 5)
sampleMenu([normal], 6)
assert(menuScene.bank.drifts[1]?.heights == depths)
sampleMenu([], 7)
sampleMenu([], 8)
assert(menuScene.bank.drifts[1] == nil)
print("Menu, transient missing windows, job continuity and real closure passed")

let screenOverlay = row(monitor, NSWindow.Level.floating.rawValue, 42)
let overlayModel = Snow(monitor.size)
overlayModel.update(visibleSurfaces([screenOverlay, normal], excluding: 39, displays: [monitor]))
assert(overlayModel.ledges.count == 1)
overlayModel.snowDuration = 15
overlayModel.iceDuration = 15
for _ in 0..<310 { overlayModel.tick(0.05) }
assert(overlayModel.bank.drifts[1]!.height(180) > 8)
assert(overlayModel.bank.drifts[1]!.iceProgress(180) == 1)
overlayModel.update(
  visibleSurfaces([row(monitor, 0, 42), normal], excluding: 39, displays: [monitor]))
assert(overlayModel.ledges.isEmpty)
overlayModel.update(
  visibleSurfaces([row(panel.frame, 3, 42), normal], excluding: 39, displays: [monitor]))
assert(overlayModel.ledges.map(\.range) == [108..<180, 234..<692])
print("Screen overlay, ordinary windows, snow and ice passed")

for threshold: CGFloat in [0.1, 0.25, 0.5, 0.75, 1] {
  let m = Snow(desk.size)
  m.update([back])
  let j = Janitor()
  j.settings.threshold = threshold
  m.bank.drifts[1]?.grow(8..<592, seconds: 900 * (threshold - 0.01), iceDelta: 1)
  _ = j.advance(0.05, snow: m, workArea: desk)
  assert(j.job == nil)
  m.bank.drifts[1]?.grow(8..<592, seconds: 9.1)
  for _ in 0..<12 { _ = j.advance(0.05, snow: m, workArea: desk) }
  assert(j.job != nil)
}
for speed: CGFloat in [0.5, 1, 1.5, 2] {
  let m = Snow(desk.size)
  m.update([back])
  m.bank.drifts[1]?.grow(8..<592, seconds: 900, iceDelta: 1)
  let j = Janitor()
  j.settings.speed = speed
  j.settings.restInterval = 0
  var seconds: CGFloat = 0
  repeat {
    _ = j.advance(0.05, snow: m, workArea: desk)
    seconds += 0.05
    assert(j.pose == .sweeping && seconds < 30)
  } while j.job != nil
  assert(abs(seconds - 0.35 - 10.5 / speed) < 0.1)
}
for interval: CGFloat in [5, 10, 15, 30, 60] {
  let m = Snow(CGSize(width: 4200, height: 800))
  m.update([window(7, 100, 200, 3950)])
  m.bank.drifts[7]?.grow(8..<3942, seconds: 900)
  let j = Janitor()
  j.settings.restInterval = interval
  var seconds: CGFloat = 0
  while j.pose == .sweeping && seconds < 65 {
    _ = j.advance(0.05, snow: m, workArea: desk)
    seconds += 0.05
  }
  assert(abs(seconds - interval) < 0.6)
}
print("Worker thresholds, speed, and breaks passed")

// A panel obscures the next stroke, then hides the entire window. The
// remaining snow is below the admission threshold, but the pass must resume.
let routeModel = Snow(desk.size)
routeModel.update([back])
routeModel.bank.drifts[1]?.grow(8..<592, seconds: 900, iceDelta: 1)
let routeWorker = Janitor()
routeWorker.settings.threshold = 1
routeWorker.settings.restInterval = 0
var swept: Set<Int> = []
func runRoute(_ ticks: Int) {
  for _ in 0..<ticks {
    if let patch = routeWorker.advance(0.05, snow: routeModel, workArea: desk) {
      for x in Int(patch.edge.range.lowerBound)..<Int(patch.edge.range.upperBound) {
        assert(swept.insert(x).inserted)
      }
    }
  }
}
runRoute(30)
routeModel.update([panel, back])
runRoute(50)
assert(!swept.contains(200) && swept.contains(250))
routeModel.update([cover, back])
runRoute(30)
assert(routeWorker.job == nil)
routeModel.update([back])
runRoute(300)
assert(swept == Set(108..<692))
assert(!routeModel.bank.drifts[1]!.hasIce)
assert(routeModel.bank.drifts[1]!.heights.allSatisfy { $0 == 0 })
let wider = window(1, 100, 200, 833)
routeModel.bank.drifts[1]?.grow(8..<592, seconds: 900, iceDelta: 1)
swept.removeAll()
runRoute(45)
routeModel.update([wider])
runRoute(400)
assert(swept == Set(108..<925))
print("Interrupted, split and resized routes passed")

// Even if the first window fills up again before the next dispatch, each
// eligible window gets a turn. Also exercise a window split by a panel.
func rotationTest(split: Bool) -> [Int] {
  let m = Snow(CGSize(width: 1300, height: 800))
  let j = Janitor()
  j.settings = .init(speed: 2, restInterval: 0, threshold: 0.1)
  m.snowDuration = 15
  let windows = [window(11, 10, 160, 360), window(12, 420, 220, 260), window(13, 720, 270, 480)]
  let blocker = Surface(
    id: 40, frame: CGRect(x: 160, y: 120, width: 50, height: 80), collects: false)
  m.update(split ? [blocker] + windows : windows)
  for w in windows { m.bank.drifts[w.id]?.grow(8..<(w.frame.width - 8), seconds: 900) }
  var turns: [Int] = []
  var inPass = false
  for _ in 0..<2400 {
    m.tick(0.05)
    if split && turns.count == 1 && j.job == nil { m.update(windows) }
    if let patch = j.advance(0.05, snow: m, workArea: CGRect(origin: .zero, size: m.size)), !inPass
    {
      turns.append(patch.edge.id)
      inPass = true
    }
    if j.job == nil { inPass = false }
    if turns.count == 6 { break }
  }
  return turns
}
for split in [false, true] {
  let order = rotationTest(split: split)
  print("Rotation with overlap = \(split):", order)
  assert(order == [11, 12, 13, 11, 12, 13])
}

let sitting = Janitor()
sitting.settings.restInterval = 5
let restingModel = Snow(CGSize(width: 2000, height: 1000))
let ledgeWindow = window(25, 70, 275, 1500)
restingModel.update([ledgeWindow])
restingModel.bank.drifts[25]?.grow(8..<1492, seconds: 900)
let room = CGRect(x: 0, y: 25, width: 2000, height: 975)
for _ in 0..<1350 {
  _ = sitting.advance(0.05, snow: restingModel, workArea: room)
  if sitting.pose == .drinking { break }
}
assert(sitting.pose == .drinking && sitting.feet.y == ledgeWindow.frame.minY)
let seat = sitting.feet
let cursorBefore = sitting.job!.next
restingModel.update([window(25, 94, 310, 1500)])
_ = sitting.advance(0.05, snow: restingModel, workArea: room)
assert(sitting.feet == CGPoint(x: seat.x + 24, y: 310))
var continued: Janitor.Stroke?
for _ in 0..<120 {
  continued = sitting.advance(0.05, snow: restingModel, workArea: room)
  if continued != nil { break }
}
assert(continued?.edge.range.lowerBound == 94 + cursorBefore)
print("Seat follows its window, then work resumes")

let performer = Janitor()
performer.settings.restInterval = 0.9
let stage = Snow(room.size)
stage.update([ledgeWindow])
stage.bank.drifts[25]!.grow(8..<1492, seconds: 900, iceDelta: 1)
var sequence: [Janitor.Pose] = []
var lastPose = Janitor.Pose.sweeping
var saved: CGFloat?
for _ in 0..<3600 {
  let stroke = performer.advance(0.05, snow: stage, workArea: room)
  if performer.pose != .sweeping {
    if lastPose != performer.pose {
      sequence.append(performer.pose)
      saved = performer.job!.next
    } else {
      assert(stroke == nil && saved == performer.job!.next)
      assert(performer.feet.y == ledgeWindow.frame.minY)
    }
  } else if let saved, let stroke, lastPose == .sweeping,
    stroke.edge.range.lowerBound >= saved + ledgeWindow.frame.minX
  {
    assert(stroke.edge.range.lowerBound == saved + ledgeWindow.frame.minX)
    if sequence.count == 25 { break }
  }
  if stroke != nil && performer.pose == .sweeping { saved = nil }
  lastPose = performer.pose
}
assert(sequence.count == 25)
for i in 1..<sequence.count { assert(sequence[i] != sequence[i - 1]) }
for i in stride(from: 0, to: sequence.count, by: 5) {
  assert(Set(sequence[i..<(i + 5)]) == [.kazachok, .wave, .hakken, .leaning, .drinking])
}
assert(saved != nil && performer.pose == .sweeping)
print("Five shuffled rounds without consecutive repeats and resumption passed")

for power in PowerMode.allCases {
  assert(power.desktopRate(thermal: .critical) == 20)
  assert(power.desktopRate(thermal: .serious) == 20)
  assert(power.desktopRate(thermal: .nominal) == (power == .ultra ? 20 : 0))
  assert(power.desktopRate(thermal: .fair) == (power == .ultra ? 20 : 0))
  assert(power.scanInterval(saving: false, moving: true, active: false) == 0)
  assert(power.scanInterval(saving: true, moving: false, active: true) == 0.1)
  assert(power.conservesPower(onBattery: true, lowPower: false) == (power != .quality))
  assert(power.conservesPower(onBattery: false, lowPower: true) == (power != .quality))
  assert(power.conservesPower(onBattery: false, lowPower: false) == (power == .economy || power == .ultra))
}
let hidden = Snow(CGSize(width: 1000, height: 800))
hidden.update([back])
hidden.flakes = [Flake(x: 350, y: 50, radius: 2, speed: 28, phase: 1)]
assert(hidden.tick(0.5, simulateFlakes: false))
assert(hidden.flakes[0].y == 50 && hidden.bank.drifts[1]!.height(200) > 0)
for wind in [true, false] {
  hidden.wind = wind
  let start = hidden.time
  let flake = hidden.flakes[0]
  for _ in 1...60 {
    hidden.tick(1.0 / 30)
    let target = flake.position(at: hidden.time, from: start, wind: wind)
    assert(abs(target.x - hidden.flakes[0].x) < 0.00001)
    assert(abs(target.y - hidden.flakes[0].y) < 0.00001)
  }
}
print("Power policies, hidden desktop and interpolated snow trajectories passed")
let saturated = Snow(CGSize(width: 1000, height: 800))
saturated.update([back])
saturated.bank.drifts[1]!.grow(8..<592, seconds: 1000, iceDelta: 1)
assert(!saturated.tick(0.5) && saturated.changedEdges.isEmpty)
saturated.bank.drifts[1]!.clear(100..<140)
assert(saturated.tick(0.5) && saturated.changedEdges.count == 1)
let dot = Particle()
dot.update(hidden.flakes[0], time: hidden.time, wind: true, force: true, quality: false)
assert(dot.layer.animation(forKey: "flight") is CAKeyframeAnimation)
print("Static ledges, regrowth and particle animations passed")

assert(Janitor.Pose.hakken.duration == 8.8)
var lastSample: [CGFloat] = []
for i in 0..<264 {
  let sample = Hakken(CGFloat(i) / 264).v
  assert(sample.count == 22 && sample.allSatisfy { $0.isFinite })
  assert(sample != lastSample)
  assert(Hakken((CGFloat(i) + 0.99) / 264).v == sample)
  lastSample = sample
}
assert(Hakken(1).v == lastSample)
print("Hakken timing and all 264 samples passed")
let slowLights = Blink(pattern: .sparkle, period: 2.4)
assert(slowLights.standaloneRate(saving: true, thermalLimit: 0) == 20)
assert(slowLights.standaloneRate(saving: false, thermalLimit: 0) == 30)
assert(Blink(pattern: .steady).standaloneRate(saving: true, thermalLimit: 20) == 0)
assert(Blink(period: 0.55).standaloneRate(saving: true, thermalLimit: 0) == 30)
assert(PowerMode.automatic.scanInterval(saving: false, moving: false, active: false, idle: 20) == 0.8)
assert(PowerMode.automatic.scanInterval(saving: true, moving: true, active: false, idle: 20) == 0)
assert(PowerMode.quality.scanInterval(saving: true, moving: false, active: false, idle: 20) == 0.1)
print("Idle tracking and standalone lighting passed")
let field125 = FreezeMap(size: CGSize(width: 523, height: 279))
for progress: CGFloat in [0, 0.02, 0.25, 0.5, 0.88, 1, 0] {
  let mask = field125.mask(progress)!
  let data = mask.dataProvider!.data!
  let front = Float(progress) * 1.07 + 0.035
  for i in field125.arrival.indices {
    let t = max(0, min(1, (front - field125.arrival[i]) * 10))
    let byte = UInt8(255 * t * t * (3 - 2 * t))
    for c in 0..<4 { assert(CFDataGetBytePtr(data)![4*i+c] == byte) }
  }
}
print("Frost mask matches the 1.24 formula byte for byte")
