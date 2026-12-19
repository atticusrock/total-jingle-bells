import AppKit

final class SnowView: NSView {
  override var isFlipped: Bool { true }
  // Both roots are transparent containers. AppKit otherwise creates full-screen
  // drawing surfaces even on the desktop, which has no custom pixels at all.
  override var wantsUpdateLayer: Bool { true }
  private var strips: [CALayer] = []
  private var damage: [CGRect] = []

  func invalidateSnow(_ rect: CGRect) {
    guard !desktop, rect.intersects(bounds) else { return }
    damage.append(rect)
    needsDisplay = true
  }

  // Merge overlapping ledges vertically so they share a single bitmap and the
  // original drawing order. Round outwards to keep the global pixel grid.
  func stripFrames() -> [CGRect] {
    var frames: [CGRect] = []
    for edge in snow.ledges {
      var rect = edge.paintBounds
      if !icicles { rect.size.height = 20 }
      // Preserve Quartz raster tile alignment, including Retina displays.
      let grid = 64 / scale
      let x = floor(rect.minX / grid) * grid
      let y = floor(rect.minY / grid) * grid
      rect = CGRect(x: x, y: y, width: ceil(rect.maxX / grid) * grid - x,
                    height: ceil(rect.maxY / grid) * grid - y).intersection(bounds).integral
      if rect.isEmpty { continue }
      if let last = frames.last, last.maxY >= rect.minY {
        frames[frames.count - 1] = last.union(rect)
      } else {
        frames.append(rect)
      }
    }
    return frames
  }

  override func updateLayer() {
    guard !desktop, let root = layer else { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer {
      damage.removeAll(keepingCapacity: true)
      CATransaction.commit()
    }
    let frames = stripFrames()
    while strips.count > frames.count { strips.removeLast().removeFromSuperlayer() }
    for (index, rect) in frames.enumerated() {
      if index == strips.count {
        let strip = CALayer()
        strip.contentsScale = scale
        strip.zPosition = -1
        root.addSublayer(strip)
        strips.append(strip)
      }
      let strip = strips[index]
      if strip.frame == rect && !damage.isEmpty && !damage.contains(where: { $0.intersects(rect) }) {
        continue
      }
      guard let bitmap = snowImage(in: rect) else { strip.contents = nil; continue }
      strip.frame = rect
      strip.contents = bitmap
    }
  }

  func snowImage(in rect: CGRect) -> CGImage? {
    guard let c = CGContext(data: nil, width: Int(rect.width * scale),
      height: Int(rect.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
      space: Self.rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    c.scaleBy(x: scale, y: -scale)
    c.translateBy(x: -rect.minX, y: -rect.maxY)
    paintSnow(c, rect)
    return c.makeImage()
  }
  let snow: Snow
  let origin: CGPoint
  let desktop: Bool
  let border: CGRect
  let scale: CGFloat
  let frost = Frost()
  let worker = Janitor()
  let workArea: CGRect
  var janitor = false {
    didSet { if !janitor { stopWorker() } }
  }
  func stopWorker() {
    workerSprite.removeFromSuperlayer()
    workerSprite.contents = nil
    strokeImages.removeAll()
    restImages.removeAllObjects()
    worker.stop()
  }
  var icicles = true { didSet { if oldValue != icicles { invalidateSnow(bounds) } } }
  func setLighting(_ bright: Bool, blink: Blink) {
    guard desktop else { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    if lights {
      Lights.install(on: garland, in: border, scale: scale, bright: bright, blink: blink, nativeRate: nativeLightRate)
    } else {
      garland.sublayers = nil
    }
    CATransaction.commit()
  }
  private var falls: [Snowfall] = []
  private var breakingIce: [IceFall] = []
  var nativeLightRate = false
  var lights = true { didSet { garland.isHidden = !lights } }
  private let garland = CALayer()
  #if METAL_SNOW
  private var metal: MetalSnow?
  var usesMetal: Bool { metal != nil }
  func enableMetal() {
    guard let renderer = MetalSnow(bounds: bounds, scale: scale, image: Self.sprite) else { return }
    metal = renderer
    layer?.insertSublayer(renderer.layer, below: garland)
  }
  #endif
  private var particles: [Particle] = []
  var restartMotion = true
  var hasFalls: Bool { !falls.isEmpty || !breakingIce.isEmpty }
  private static let gradient = CGGradient(colorsSpace: nil, colors: [
    NSColor.white.cgColor,
    NSColor(calibratedRed: 0.73, green: 0.86, blue: 0.98, alpha: 0.94).cgColor
  ] as CFArray, locations: nil)!
  private static let sprite: CGImage = {
    let c = CGContext(
      data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.setLineWidth(3)
    c.setStrokeColor(CGColor(red: 0.26, green: 0.5, blue: 0.73, alpha: 0.4))
    c.setFillColor(gray: 1, alpha: 1)
    c.addEllipse(in: CGRect(x: 2, y: 2, width: 28, height: 28))
    c.drawPath(using: .fillStroke)
    return c.makeImage()!
  }()
  init(screen: NSScreen, mainHeight: CGFloat, model: Snow, desktop: Bool) {
    scale = screen.backingScaleFactor
    self.desktop = desktop
    self.snow = model
    let top = max(0, screen.frame.maxY - screen.visibleFrame.maxY)
    workArea = CGRect(
      x: screen.visibleFrame.minX - screen.frame.minX, y: top, width: screen.visibleFrame.width,
      height: screen.visibleFrame.height)
    border = CGRect(
      x: 7, y: top + 6, width: screen.frame.width - 14, height: screen.frame.height - top - 13)
    origin = CGPoint(x: screen.frame.minX, y: mainHeight - screen.frame.maxY)
    super.init(frame: CGRect(origin: .zero, size: screen.frame.size))
    wantsLayer = true
    if desktop {
      garland.frame = bounds
      layer?.addSublayer(garland)

    }
  }
  required init?(coder: NSCoder) { fatalError() }

  func detach(_ edge: Ledge, _ frame: CGRect, _ sweep: Sweep, _ layer: CALayer) {
    falls.append(Snowfall(edge: edge, frame: frame, sweep: sweep, parent: layer))
    if icicles {
      for spike in Ice.spikes(edge: edge, frame: frame, drift: sweep.drift, windows: snow.surfaces)
      {
        breakingIce.append(IceFall(spike: spike, direction: sweep.direction, parent: layer))
      }
    }
  }

  // Only submit the character's small bitmap while the broom moves.
  // Keep the original display scale, subpixel origin and foreground clipping.
  private let workerSprite = CALayer()
  private var strokeImages: [Int: CGImage] = [:]
  private let restImages: NSCache<NSNumber, CGImage> = {
    let cache = NSCache<NSNumber, CGImage>()
    cache.totalCostLimit = 4 * 1024 * 1024
    return cache
  }()
  private static let rgb = CGColorSpaceCreateDeviceRGB()
  private func displayWorker(on parent: CALayer) {
    guard let rect = worker.dirtyRect else {
      if workerSprite.superlayer != nil { workerSprite.removeFromSuperlayer() }
      return
    }
    // Reuse only full-scale unobstructed frames.
    // The slowest setting displays 30 poses per stroke.
    // Keep the non-repeating, fast kicks at their exact phase. Breathing
    // and the wave repeat after half a cycle once the envelope is flat.
    let sweeping = worker.pose == .sweeping
    let looping = worker.pose == .leaning ||
      (worker.pose == .wave && (0.1...0.9).contains(worker.phase))
    let clear = (sweeping || looping) && worker.scale == 1 &&
      !snow.surfaces.prefix(while: { $0.id != worker.job?.id }).contains { $0.frame.intersects(rect) }
    let frame = clear ? rect : rect.integral
    let frames = sweeping ? 60 : Int(ceil(worker.pose.duration * 60))
    let sample = Int((worker.phase * CGFloat(frames)).rounded()) % (sweeping ? frames : frames + 1)
    let key = NSNumber(value: worker.pose.rawValue * 10000 + sample % (frames / 2))
    let image: CGImage
    if clear, let cached = sweeping ? strokeImages[sample] : restImages.object(forKey: key) {
      image = cached
    } else {
      guard let c = CGContext(data: nil, width: Int(frame.width * scale),
        height: Int(frame.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
        space: Self.rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
      c.scaleBy(x: scale, y: -scale)
      c.translateBy(x: -frame.minX, y: -frame.maxY)
      worker.draw(c, windows: snow.surfaces, sweepPhase: clear ? CGFloat(sample) / CGFloat(frames) : nil)
      guard let bitmap = c.makeImage() else { return }
      image = bitmap
      if clear && sweeping { strokeImages[sample] = image }
      if clear && !sweeping {
        restImages.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
      }
    }
    if workerSprite.superlayer == nil {
      workerSprite.contentsScale = scale
      parent.insertSublayer(workerSprite, at: 0)
    }
    workerSprite.frame = frame
    workerSprite.contents = image
  }

  func clean(_ dt: CGFloat) {
    guard janitor, let layer else { return }
    let stroke = worker.advance(dt, snow: snow, workArea: workArea)
    guard stroke != nil || worker.job != nil || workerSprite.superlayer != nil else { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    if let stroke {
      detach(stroke.edge, stroke.frame, stroke.sweep, layer)
      invalidateSnow(
        CGRect(
          x: stroke.edge.range.lowerBound - 10, y: stroke.edge.y - 19, width: Janitor.stride + 20,
          height: 68))
    }
    displayWorker(on: layer)
    CATransaction.commit()
  }

  func animateFalls(_ dt: CGFloat) {
    guard !falls.isEmpty || !breakingIce.isEmpty else { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    falls.removeAll { !$0.advance(dt) }
    breakingIce.removeAll { !$0.advance(dt) }
    CATransaction.commit()
  }

  func sync(_ windows: [Surface]) {
    // Use the last rendered position so the detached snow lags behind the window.
    if let layer, !snow.bank.sweeps.isEmpty {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      for id in snow.bank.sweeps.keys {
        if worker.job?.id == id { workerSprite.removeFromSuperlayer() }
        worker.cancel(id)
      }
      for edge in snow.ledges {
        guard let sweep = snow.bank.sweeps[edge.id],
          let frame = snow.surfaces.first(where: { $0.id == edge.id })?.frame
        else { continue }

        detach(edge, frame, sweep, layer)
      }
      CATransaction.commit()
    }
    snow.update(
      windows.compactMap {
        let frame = $0.frame.offsetBy(dx: -origin.x, dy: -origin.y)
        return bounds.intersects(frame)
          ? Surface(id: $0.id, frame: frame, collects: $0.collects) : nil
      })
  }

  private func paintSnow(_ c: CGContext, _ dirtyRect: CGRect) {
    for edge in snow.ledges {
      guard dirtyRect.intersects(edge.paintBounds), let drift = snow.bank.drifts[edge.id],
        let f = snow.surfaces.first(where: { $0.id == edge.id })?.frame
      else { continue }
      if icicles { Ice.draw(c, edge: edge, frame: f, drift: drift, windows: snow.surfaces) }
      // Preserve the original two-point sampling grid on partial redraws.
      let left = edge.range.lowerBound
      let a = left + max(0, floor((dirtyRect.minX - left) / 2) - 1) * 2
      let b = min(edge.range.upperBound, left + (ceil((dirtyRect.maxX - left) / 2) + 1) * 2)
      guard b > a else { continue }
      let path = CGMutablePath()
      path.move(to: CGPoint(x: a, y: edge.y))
      var x = a
      while true {
        let taper = min(1, min(x - f.minX - 8, f.maxX - 8 - x) / 10)
        let h = drift.height(x - f.minX) * taper
        path.addLine(to: CGPoint(x: x, y: max(edge.ceiling, edge.y - h)))
        if x >= b { break }
        x = min(b, x + 2)
      }
      path.addLine(to: CGPoint(x: b, y: edge.y))
      path.closeSubpath()
      c.saveGState()
      c.addPath(path)
      c.clip()
      c.drawLinearGradient(
        Self.gradient, start: CGPoint(x: a, y: edge.y - 6), end: CGPoint(x: a, y: edge.y),
        options: .drawsBeforeStartLocation)
      c.restoreGState()
    }

  }
  private var nextStep: Double = 0
  func desktopClock(visible: Bool, rate: Int, now: Double) {
    guard desktop, let layer else { return }
    let automatic = visible && rate == 0
    if automatic && layer.speed == 1 { return }
    if !visible && layer.speed == 0 { return }
    if visible && rate > 0 && layer.speed == 0 && now + 0.003 < nextStep { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    layer.speed = automatic ? 1 : 0
    layer.timeOffset = automatic ? 0 : now
    if visible && rate > 0 {
      let interval = 1 / Double(rate)
      nextStep = abs(now - nextStep) < interval ? nextStep + interval : now + interval
    } else { nextStep = 0 }
    CATransaction.commit()
  }

  func animateDesktop(quality: Bool) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    frost.advance(to: snow.time)
    #if METAL_SNOW
    if let renderer = metal {
      if renderer.render(snow.flakes) {
        CATransaction.commit()
        return
      }
      renderer.layer.removeFromSuperlayer()
      metal = nil
      NSLog("Reverting to Core Animation")
    }
    #endif
    while particles.count > snow.flakes.count { particles.removeLast().layer.removeFromSuperlayer() }
    while particles.count < snow.flakes.count {
      let dot = Particle()
      dot.layer.contents = Self.sprite
      layer?.insertSublayer(dot.layer, below: garland)
      particles.append(dot)
    }
    for (i, p) in snow.flakes.enumerated() {
      particles[i].update(p, time: snow.time, wind: snow.wind, force: restartMotion, quality: quality)
    }
    restartMotion = false
    CATransaction.commit()
  }
}

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
  let bank = SnowBank()
  var panels: [NSWindow] = []
  var views: [SnowView] = []
  private var screens: [(desktop: SnowView, overlay: SnowView)] = []
  private let tracker = WindowTracker()
  private var mode = PowerMode.automatic
  private var saving = false
  private var desktopRate = 0
  private var fastOverlay = false
  private var pendingSnowTime: Double = 0
  private var lighting = Blink()
  private var lastChange: Double = 0
  private var snowEnabled: Bool { prefs.bool(forKey: "snowEnabled") }
  private var disabledDisplays: [String] { prefs.stringArray(forKey: "disabledDisplays") ?? [] }
  private func displayKey(_ screen: NSScreen) -> String {
    let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
    guard let id = number?.uint32Value, let uuid = CGDisplayCreateUUIDFromDisplayID(id) else {
      return screen.localizedName
    }
    return CFUUIDCreateString(nil, uuid.takeRetainedValue()) as String
  }
  private var nextPowerCheck: Double = 0
  private var activeUntil: Double = 0
  private var mouse = CGPoint.zero
  private var wasDown = false
  private var blocked = Set<String>()
  private var inputMonitor: Any?
  private var suspended: Bool { paused || !blocked.isEmpty }
  var status: NSStatusItem!
  var timer: Timer?
  var last = CACurrentMediaTime(), refresh: Double = 0
  var paused = false
  var previewRemaining: CGFloat = 0
  let durations = [15, 60, 300, 600, 900, 1800, 3600, 10800]
  let defaults = ["snowDuration": 900, "iceDuration": 600, "frostDuration": 10800]
  var blink: Blink {
    let pattern = Blink.Pattern(rawValue: prefs.integer(forKey: "pattern")) ?? .alternating
    let speed = min(Blink.periods.count - 1, max(0, prefs.integer(forKey: "tempo")))
    let contrast = min(Blink.lows.count - 1, max(0, prefs.integer(forKey: "contrast")))
    return Blink(pattern: pattern, period: Blink.periods[speed], low: Blink.lows[contrast])
  }
  func duration(_ key: String) -> Int {
    let seconds = prefs.integer(forKey: key)
    return durations.contains(seconds) ? seconds : (defaults[key] ?? 900)
  }
  let workerOptions: [(String, String, [Int], [String])] = [
    (NSLocalizedString("Sweeping Speed", comment: ""), "workerSpeed", [50, 100, 150, 200], [NSLocalizedString("0.5×", comment: ""), "1×", NSLocalizedString("1.5×", comment: ""), "2×"]),
    (
      NSLocalizedString("Breaks", comment: ""), "workerBreak", [5, 10, 15, 30, 60, 0],
      [NSLocalizedString("Every 5 seconds", comment: ""), NSLocalizedString("Every 10 seconds", comment: ""), NSLocalizedString("Every 15 seconds", comment: ""), NSLocalizedString("Every 30 seconds", comment: ""), NSLocalizedString("Every minute", comment: ""), NSLocalizedString("No breaks", comment: "")]
    ),
    (
      NSLocalizedString("Start Sweeping", comment: ""), "workerSnow", [10, 25, 50, 75, 100],
      [NSLocalizedString("At 10% snow cover", comment: ""), NSLocalizedString("At 25% snow cover", comment: ""), NSLocalizedString("At 50% snow cover", comment: ""), NSLocalizedString("At 75% snow cover", comment: ""), NSLocalizedString("At 100% snow cover", comment: "")]
    ),
  ]
  var workerSettings: Janitor.Settings {
    Janitor.Settings(
      speed: CGFloat(prefs.integer(forKey: "workerSpeed")) / 100,
      restInterval: CGFloat(prefs.integer(forKey: "workerBreak")),
      threshold: CGFloat(prefs.integer(forKey: "workerSnow")) / 100)
  }
  let prefs = UserDefaults.standard
  var level: Int { min(2, max(0, prefs.integer(forKey: "density"))) }
  var wind: Bool { prefs.bool(forKey: "wind") }

  func applicationDidFinishLaunching(_ notification: Notification) {
    prefs.register(defaults: [
      "snowEnabled": true, "workerSpeed": 100, "workerBreak": 15, "workerSnow": 50,
      "tempo": 1, "contrast": 1, "pattern": 0,
      "density": 1, "wind": true, "lights": true, "bright": true, "icicles": true, "frost": true,
    ])
    status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    status.button?.image = NSImage(systemSymbolName: "snowflake", accessibilityDescription: "Total Jingle Bells")
    status.button?.toolTip = "Total Jingle Bells"
    status.menu = NSMenu()
    status.menu?.delegate = self
    mode = PowerMode(rawValue: prefs.integer(forKey: "powerMode")) ?? .automatic
    observeActivity()
    rebuild()
    run()
  }
  private struct DisplayLayout: Equatable {
    let number: NSNumber?
    let frame: CGRect
    let visibleFrame: CGRect
    let scale: CGFloat
    init(_ screen: NSScreen) {
      number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
      frame = screen.frame
      visibleFrame = screen.visibleFrame
      scale = screen.backingScaleFactor
    }
  }
  private var layout: [DisplayLayout] = []
  private var pendingLayout: DispatchWorkItem?

  func applicationDidChangeScreenParameters(_ notification: Notification) {
    // AppKit can signal several transient changes without moving a display.
    pendingLayout?.cancel()
    let check = DispatchWorkItem { [weak self] in self?.rebuild() }
    pendingLayout = check
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: check)
  }
  func rebuild() {
    let displays = NSScreen.screens
    let next = displays.map(DisplayLayout.init)
    guard let height = displays.first?.frame.height, next != layout else { return }
    layout = next
    lighting = blink
    panels.forEach { $0.orderOut(nil) }
    panels.removeAll()
    screens.removeAll()
    views.removeAll()
    for screen in displays where !disabledDisplays.contains(displayKey(screen)) && (snowEnabled || prefs.bool(forKey: "lights")) {
      let model = Snow(screen.frame.size, bank: bank)
      if snowEnabled { model.density(level) }
      model.wind = wind
      model.batchSlowGrowth = true
      model.displayScale = screen.backingScaleFactor
      model.snowDuration = CGFloat(duration("snowDuration"))
      model.iceDuration = CGFloat(duration("iceDuration"))
      if previewRemaining > 0 {
        model.snowDuration = 15
        model.iceDuration = 15
      }
      for desktop in [true, false] where desktop || snowEnabled {
        let panel = NSPanel(
          contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
          backing: .buffered, defer: false)
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level =
          desktop
          ? NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) - 1) : .floating
        panel.collectionBehavior = [
          .canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary,
        ]
        let view = SnowView(screen: screen, mainHeight: height, model: model, desktop: desktop)
        view.nativeLightRate = mode == .quality
        view.lights = prefs.bool(forKey: "lights")
        view.setLighting(prefs.bool(forKey: "bright"), blink: blink)
        view.worker.settings = workerSettings
        view.janitor = !desktop && prefs.bool(forKey: "janitor")
        view.icicles = prefs.bool(forKey: "icicles")
        if desktop {
          #if METAL_SNOW
          if snowEnabled { view.enableMetal() }
          #endif
          view.frost.duration = previewRemaining > 0 ? 15 : CGFloat(duration("frostDuration"))
          view.frost.configure(view.layer!, enabled: snowEnabled && prefs.bool(forKey: "frost"), time: model.time)
        }
        panel.contentView = view
        panel.setFrame(screen.frame, display: true)
        panels.append(panel)
        if !desktop, let background = views.last { screens.append((background, view)) }
        views.append(view)
        if !suspended { panel.orderFrontRegardless() }
      }
    }
    refresh = 0
  }
  private func observeActivity() {
    _ = NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification,
      object: nil, queue: .main) { [weak self] _ in
        self?.nextPowerCheck = 0
        self?.wakeScan()
      }
    let workspace = NSWorkspace.shared.notificationCenter
    func watch(_ center: NotificationCenter, _ name: Notification.Name, _ key: String, _ stop: Bool) {
      _ = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
        guard let self else { return }
        let old = self.suspended
        if stop { self.blocked.insert(key) } else { self.blocked.remove(key) }
        if old != self.suspended { self.updateActivity() }
      }
    }
    watch(workspace, NSWorkspace.screensDidSleepNotification, "display", true)
    watch(workspace, NSWorkspace.screensDidWakeNotification, "display", false)
    watch(workspace, NSWorkspace.sessionDidResignActiveNotification, "session", true)
    watch(workspace, NSWorkspace.sessionDidBecomeActiveNotification, "session", false)
    let distributed = DistributedNotificationCenter.default()
    watch(distributed, .init("com.apple.screenIsLocked"), "lock", true)
    watch(distributed, .init("com.apple.screenIsUnlocked"), "lock", false)
    for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification] {
      _ = workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.wakeScan() }
    }
    _ = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification,
      object: nil, queue: .main) { [weak self] _ in self?.wakeScan() }
    inputMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) {
      [weak self] _ in
      guard let self, !self.screens.isEmpty else { return }
      self.wakeScan()
    }
  }

  private func wakeScan() {
    guard !suspended else { return }
    refresh = 0
    // A click without a drag needs one scan. Only real changes trigger fast tracking.
    if (timer?.timeInterval ?? 1) > 0.04 { schedule(1 / 30.0) }
  }

  private func updateActivity() {
    if suspended {
      timer?.invalidate()
      timer = nil
      views.forEach { $0.desktopClock(visible: false, rate: 0, now: CACurrentMediaTime()) }
      panels.forEach { $0.orderOut(nil) }
    } else {
      refresh = 0
      views.forEach { $0.restartMotion = true }
      panels.forEach { $0.orderFrontRegardless() }
      run()
    }
  }

  func run() {
    pendingSnowTime = 0
    last = CACurrentMediaTime()
    schedule(1 / 30.0)
  }

  private func schedule(_ interval: Double) {
    guard !suspended, timer?.timeInterval != interval else { return }
    timer?.invalidate()
    let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.frame() }
    t.tolerance = interval * (interval > 0.1 ? 0.1 : 0.02)
    timer = t
    RunLoop.main.add(t, forMode: .common)
  }

  func frame() {
    guard !suspended else { return }
    let now = CACurrentMediaTime()
    if now >= nextPowerCheck {
      saving = mode.conservesPower(onBattery: PowerMode.onBattery(), lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
      desktopRate = mode.desktopRate(thermal: ProcessInfo.processInfo.thermalState)
      nextPowerCheck = now + 15
    }
    var driving = false
    #if METAL_SNOW
    var rendering = false
    #else
    let rendering = false
    #endif
    let animated = !screens.isEmpty || lighting.pattern != .steady
    let clockRate = screens.isEmpty && mode != .quality
      ? lighting.standaloneRate(saving: saving, thermalLimit: desktopRate) : desktopRate
    for view in views where view.desktop {
      let visible = view.window?.occlusionState.contains(.visible) == true
      #if METAL_SNOW
      rendering = rendering || (visible && view.usesMetal)
      #endif
      let rate = animated ? clockRate : 0
      view.desktopClock(visible: visible, rate: rate, now: now)
      driving = driving || (visible && rate > 0)
    }
    if screens.isEmpty {
      // Lights alone need neither a window list nor a physics simulation.
      last = now
      if driving { schedule(1 / Double(clockRate)) }
      else { timer?.invalidate(); timer = nil }
      return
    }
    // The desktop clock can advance without rebuilding trajectories or
    // calculating collisions every time. Input and debris bypass batching.
    if !rendering && driving && !fastOverlay && !wasDown && now >= activeUntil && now < refresh &&
       previewRemaining <= 0 && now - last < 0.095 { return }
    let down = NSEvent.pressedMouseButtons & 1 == 1
    let moving = down && (!wasDown || mouse != NSEvent.mouseLocation)
    if down { mouse = NSEvent.mouseLocation }
    let released = wasDown && !down
    wasDown = down
    if now >= refresh || moving || released {
      let force = refresh == 0 || moving || released
      if let list = tracker.windowList(bank: bank, now: now, force: force) {
        if force || tracker.changed { lastChange = now }
        if tracker.changed { activeUntil = now + 0.5 }
        if tracker.changed || force || !bank.sweeps.isEmpty {
          for (_, view) in screens {
            let before = view.snow.ledges
            let previous = view.snow.surfaces
            view.sync(list)
            if previous != view.snow.surfaces || !bank.sweeps.isEmpty {
              for edge in before { view.invalidateSnow(edge.paintBounds) }
              for edge in view.snow.ledges { view.invalidateSnow(edge.paintBounds) }
            }
          }
        }
      }
      refresh = now + mode.scanInterval(saving: saving, moving: moving, active: now < activeUntil, idle: now - lastChange)
    }
    let elapsed = now - last
    let dt = min(elapsed, 0.2)
    // A changed stack needs a 100 ms rescan, not 30 Hz physics and
    // transactions. Core Animation continues the existing trajectories.
    var animate = moving || previewRemaining > 0 || mode == .quality
    pendingSnowTime += elapsed
    let simulate = rendering || animate || !fastOverlay || pendingSnowTime >= 0.095
    let snowElapsed = pendingSnowTime
    if simulate { pendingSnowTime = 0 }
    var hasScene = false
    for (desktop, overlay) in screens {
      let visible = desktop.window?.occlusionState.contains(.visible) == true
      let snow = desktop.snow
      hasScene = hasScene || visible || !snow.ledges.isEmpty
      if simulate {
        let snowDelta = min(snowElapsed, 0.2)
        // Core Animation runs independently. Keep the collision resolution at 30 Hz
        // even when we wake less often to submit batches of particle trajectories.
        let steps = visible && !snow.ledges.isEmpty ? max(1, Int((snowDelta * 30).rounded())) : 1
        for _ in 0..<steps {
          if snow.tick(visible ? snowDelta / CGFloat(steps) : min(snowElapsed, 1), simulateFlakes: visible) {
            for edge in snow.changedEdges { overlay.invalidateSnow(edge.paintBounds) }
          }
        }
        if visible {
          if snowElapsed > 0.2 { desktop.restartMotion = true }
          desktop.animateDesktop(quality: mode == .quality)
        } else {
          desktop.restartMotion = true
        }
      }
      if previewRemaining <= 0 { overlay.clean(dt) }
      overlay.animateFalls(dt)
      animate = animate || overlay.hasFalls || overlay.worker.job != nil
    }
    if previewRemaining > 0 {
      previewRemaining -= dt
      if previewRemaining <= 0 { applySpeed() }
    }
    fastOverlay = animate
    last = now
    #if METAL_SNOW
    if rendering && !animate && !down {
      schedule(1 / Double(desktopRate == 0 ? 30 : desktopRate))
      return
    }
    #endif
    if animate || down { schedule(1 / 30.0) }
    else if driving { schedule(1 / Double(clockRate)) }
    else if now < activeUntil { schedule(0.1) }
    else if hasScene { schedule(saving ? 0.16 : 0.125) }
    else { schedule(saving ? 0.75 : 0.5) }
  }

  @objc func selectPower(_ sender: NSMenuItem) {
    mode = PowerMode(rawValue: sender.tag) ?? .automatic
    prefs.set(mode.rawValue, forKey: "powerMode")
    nextPowerCheck = 0
    for view in views where view.desktop {
      view.restartMotion = true
      if view.nativeLightRate != (mode == .quality) {
        view.nativeLightRate = mode == .quality
        view.setLighting(prefs.bool(forKey: "bright"), blink: blink)
      }
    }
    wakeScan()
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    func item(_ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
      let it = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
      it.target = self
      return it
    }
    _ = item(paused ? NSLocalizedString("Resume Snowfall", comment: "") : NSLocalizedString("Pause Snowfall", comment: ""), #selector(toggle), "p")
    menu.addItem(.separator())
    func subgroup(_ title: String, in parent: NSMenu) -> NSMenu {
      let child = NSMenu(title: title)
      parent.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = child
      return child
    }
    func effectToggle(_ title: String, _ key: String, in parent: NSMenu) {
      let entry = parent.addItem(withTitle: title, action: #selector(effect(_:)), keyEquivalent: "")
      entry.target = self
      entry.representedObject = key
      entry.state = prefs.bool(forKey: key) ? .on : .off
    }

    item(NSLocalizedString("Snow and Window Effects", comment: ""), #selector(toggleSnow)).state = snowEnabled ? .on : .off
    item(NSLocalizedString("Holiday Lights", comment: ""), #selector(garland)).state = prefs.bool(forKey: "lights") ? .on : .off
    menu.addItem(.separator())

    let snow = subgroup(NSLocalizedString("Snow and Drifts", comment: ""), in: menu)
    let ice = subgroup(NSLocalizedString("Frost and Icicles", comment: ""), in: menu)
    let lights = subgroup(NSLocalizedString("Light Settings", comment: ""), in: menu)
    let settings = subgroup(NSLocalizedString("Janitor Settings", comment: ""), in: menu)
    for (i, title) in [NSLocalizedString("Light Snow", comment: ""), NSLocalizedString("Snowfall", comment: ""), NSLocalizedString("Blizzard", comment: "")].enumerated() {
      let entry = snow.addItem(withTitle: title, action: #selector(change(_:)), keyEquivalent: "")
      entry.target = self
      entry.tag = i
      entry.state = snowEnabled && i == level ? .on : .off
    }
    snow.addItem(.separator())
    let windItem = snow.addItem(withTitle: NSLocalizedString("Wind", comment: ""), action: #selector(breeze), keyEquivalent: "")
    windItem.target = self
    windItem.state = wind ? .on : .off

    effectToggle(NSLocalizedString("Desktop Frost", comment: ""), "frost", in: ice)
    effectToggle(NSLocalizedString("Icicles", comment: ""), "icicles", in: ice)
    ice.addItem(.separator())
    for (name, key) in [
      (NSLocalizedString("Snow Buildup Time", comment: ""), "snowDuration"),
      (NSLocalizedString("Frost Growth Time", comment: ""), "frostDuration"), (NSLocalizedString("Icicle Growth Time", comment: ""), "iceDuration"),
    ] {
      let options = subgroup(name, in: key == "snowDuration" ? snow : ice)
      for seconds in durations {
        let label =
          seconds < 60 ? NSLocalizedString("In 15 seconds", comment: "") :
          seconds < 3600 ? String(format: NSLocalizedString("In %d min", comment: ""), seconds / 60) :
          String(format: NSLocalizedString("In %d hr", comment: ""), seconds / 3600)
        let standard = seconds == (defaults[key] ?? 900)
        let option = options.addItem(
          withTitle: standard ? String(format: NSLocalizedString("%@ (default)", comment: ""), label) : label, action: #selector(speed(_:)),
          keyEquivalent: "")
        option.target = self
        option.tag = seconds
        option.representedObject = key
        option.state = duration(key) == seconds ? .on : .off
      }
    }
    ice.addItem(.separator())
    let reset = ice.addItem(withTitle: NSLocalizedString("Restart Frost and Icicle Growth", comment: ""), action: #selector(resetGrowth), keyEquivalent: "")
    reset.target = self

    effectToggle(NSLocalizedString("Bright Lights", comment: ""), "bright", in: lights)
    lights.addItem(.separator())
    for (name, key, labels) in [
      (NSLocalizedString("Pattern", comment: ""), "pattern", Blink.Pattern.allCases.map(\.title)),
      (NSLocalizedString("Speed", comment: ""), "tempo", [NSLocalizedString("Slow", comment: ""), NSLocalizedString("Medium", comment: ""), NSLocalizedString("Fast", comment: ""), NSLocalizedString("Very Fast", comment: "")]),
      (NSLocalizedString("Contrast", comment: ""), "contrast", [NSLocalizedString("Soft", comment: ""), NSLocalizedString("Medium Contrast", comment: ""), NSLocalizedString("High", comment: "")]),
    ] {
      let options = subgroup(name, in: lights)
      for (index, title) in labels.enumerated() {
        let choice = options.addItem(
          withTitle: title, action: #selector(setBlink(_:)), keyEquivalent: "")
        choice.target = self
        choice.tag = index
        choice.representedObject = key
        choice.state = prefs.integer(forKey: key) == index ? .on : .off
      }
    }
    effectToggle(NSLocalizedString("Janitor", comment: ""), "janitor", in: settings)
    settings.addItem(.separator())
    for (title, key, values, labels) in workerOptions {
      let entry = settings.addItem(withTitle: title, action: nil, keyEquivalent: "")
      let choices = NSMenu(title: title)
      entry.submenu = choices
      for (value, label) in zip(values, labels) {
        let choice = choices.addItem(
          withTitle: label, action: #selector(configureWorker(_:)), keyEquivalent: "")
        choice.tag = value
        choice.representedObject = key
        choice.target = self
        choice.state = prefs.integer(forKey: key) == value ? .on : .off
      }
    }
    menu.addItem(.separator())
    _ = item(NSLocalizedString("Grow Everything in 15 Seconds", comment: ""), #selector(preview))
    menu.addItem(.separator())
    let power = menu.addItem(withTitle: NSLocalizedString("Energy Use", comment: ""), action: nil, keyEquivalent: "")
    let choices = NSMenu(title: power.title)
    power.submenu = choices
    for option in PowerMode.allCases {
      let entry = choices.addItem(withTitle: option.title, action: #selector(selectPower(_:)), keyEquivalent: "")
      entry.target = self
      entry.tag = option.rawValue
      entry.state = mode == option ? .on : .off
    }
    let displays = menu.addItem(withTitle: NSLocalizedString("Displays", comment: ""), action: nil, keyEquivalent: "")
    let selection = NSMenu(title: displays.title)
    displays.submenu = selection
    for (index, screen) in NSScreen.screens.enumerated() {
      let key = displayKey(screen)
      let entry = selection.addItem(withTitle: "\(index + 1). \(screen.localizedName)", action: #selector(toggleDisplay(_:)), keyEquivalent: "")
      entry.target = self
      entry.representedObject = key
      entry.state = disabledDisplays.contains(key) ? .off : .on
    }
    menu.addItem(.separator())
    _ = item(NSLocalizedString("About Total Jingle Bells", comment: ""), #selector(showAbout))
    _ = item(NSLocalizedString("Quit Total Jingle Bells", comment: ""), #selector(quit), "q")
  }
  @objc func configureWorker(_ sender: NSMenuItem) {
    guard let key = sender.representedObject as? String else { return }
    prefs.set(sender.tag, forKey: key)
    for view in views where !view.desktop { view.worker.settings = workerSettings }
  }
  @objc func setBlink(_ sender: NSMenuItem) {
    guard let key = sender.representedObject as? String else { return }
    prefs.set(sender.tag, forKey: key)
    lighting = blink
    wakeScan()
    for view in views where view.desktop {
      view.setLighting(prefs.bool(forKey: "bright"), blink: blink)
    }
  }
  @objc func speed(_ sender: NSMenuItem) {
    guard let key = sender.representedObject as? String else { return }
    prefs.set(sender.tag, forKey: key)
    applySpeed()
  }
  func applySpeed() {
    previewRemaining = 0
    for view in views where view.desktop {
      view.snow.snowDuration = CGFloat(duration("snowDuration"))
      view.snow.iceDuration = CGFloat(duration("iceDuration"))
      view.frost.duration = CGFloat(duration("frostDuration"))
    }
  }
  @objc func resetGrowth() {
    applySpeed()
    for view in views where view.desktop {
      view.frost.reset(at: view.snow.time)
      view.snow.resetIce()
    }
    for (_, overlay) in screens { overlay.invalidateSnow(overlay.bounds) }
    refresh = 0
  }
  private func rebuildEffects() {
    layout = []
    rebuild()
    wakeScan()
  }
  @objc func toggleDisplay(_ sender: NSMenuItem) {
    guard let key = sender.representedObject as? String else { return }
    var disabled = Set(disabledDisplays)
    if !disabled.insert(key).inserted { disabled.remove(key) }
    prefs.set(Array(disabled), forKey: "disabledDisplays")
    rebuildEffects()
  }
  @objc func toggleSnow() {
    prefs.set(!snowEnabled, forKey: "snowEnabled")
    previewRemaining = 0
    rebuildEffects()
  }
  @objc func preview() {
    if !snowEnabled { toggleSnow() }
    views.forEach { $0.stopWorker() }
    if paused { toggle() }
    for view in views {
      if view.desktop {
        if !prefs.bool(forKey: "frost") {
          view.frost.configure(view.layer!, enabled: true, time: view.snow.time)
        }
      } else {
        view.icicles = true
      }
    }
    prefs.set(true, forKey: "frost")
    prefs.set(true, forKey: "icicles")
    resetGrowth()
    previewRemaining = 15.1
    for view in views where view.desktop {
      view.snow.snowDuration = 15
      view.snow.resetSnow()
      view.snow.iceDuration = 15
      view.frost.duration = 15
    }
  }
  @objc func toggle() {
    paused.toggle()
    updateActivity()
  }
  @objc func change(_ sender: NSMenuItem) {
    prefs.set(sender.tag, forKey: "density")
    if !snowEnabled { toggleSnow() } else { views.forEach { $0.snow.density(level) } }
  }
  @objc func breeze() {
    prefs.set(!wind, forKey: "wind")
    views.forEach { $0.snow.wind = wind; $0.restartMotion = true }
  }
  @objc func garland() {
    let on = !prefs.bool(forKey: "lights")
    prefs.set(on, forKey: "lights")
    if !snowEnabled { rebuildEffects(); return }
    for view in views where view.desktop {
      view.lights = on
      view.setLighting(prefs.bool(forKey: "bright"), blink: blink)
    }
  }
  @objc func effect(_ sender: NSMenuItem) {
    guard let key = sender.representedObject as? String else { return }
    let enabled = !prefs.bool(forKey: key)
    prefs.set(enabled, forKey: key)
    for view in views {
      switch key {
      case "janitor": view.janitor = enabled && !view.desktop
      case "bright": view.setLighting(enabled, blink: blink)
      case "icicles": view.icicles = enabled
      case "frost" where view.desktop && snowEnabled:
        view.frost.configure(view.layer!, enabled: enabled, time: view.snow.time)
      default: break
      }
    }
  }
  private lazy var about = AboutWindow()
  @objc func showAbout() {
    NSApp.activate(ignoringOtherApps: true)
    about.makeKeyAndOrderFront(nil)
  }
  @objc func quit() { NSApp.terminate(nil) }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
