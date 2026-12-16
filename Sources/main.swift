import AppKit

final class SnowView: NSView {
  override var isFlipped: Bool { true }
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
    if let old = worker.dirtyRect { setNeedsDisplay(old) }
    worker.stop()
  }
  var icicles = true { didSet { needsDisplay = true } }
  func setLighting(_ bright: Bool, blink: Blink) {
    guard desktop else { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    Lights.install(on: garland, in: border, scale: scale, bright: bright, blink: blink)
    CATransaction.commit()
  }
  private var falls: [Snowfall] = []
  private var breakingIce: [IceFall] = []
  var lights = true { didSet { garland.isHidden = !lights } }
  private let garland = CALayer()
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

  func clean(_ dt: CGFloat) {
    guard janitor, let layer else { return }
    if let old = worker.dirtyRect { setNeedsDisplay(old) }
    if let stroke = worker.advance(dt, snow: snow, workArea: workArea) {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      detach(stroke.edge, stroke.frame, stroke.sweep, layer)
      CATransaction.commit()
      setNeedsDisplay(
        CGRect(
          x: stroke.edge.range.lowerBound - 10, y: stroke.edge.y - 19, width: Janitor.stride + 20,
          height: 68))
    }
    if let current = worker.dirtyRect { setNeedsDisplay(current) }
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
        if worker.job?.id == id, let old = worker.dirtyRect { setNeedsDisplay(old) }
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

  override func draw(_ dirtyRect: NSRect) {
    guard let c = NSGraphicsContext.current?.cgContext else { return }
    c.clear(dirtyRect)
    if desktop { return }
    for edge in snow.ledges {
      guard needsToDraw(edge.paintBounds), let drift = snow.bank.drifts[edge.id],
        let f = snow.surfaces.first(where: { $0.id == edge.id })?.frame
      else { continue }
      if icicles { Ice.draw(c, edge: edge, frame: f, drift: drift, windows: snow.surfaces) }
      let a = edge.range.lowerBound
      let b = edge.range.upperBound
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
    if janitor { worker.draw(c, windows: snow.surfaces) }
  }
  func animateDesktop(quality: Bool) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    frost.advance(to: snow.time)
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
      "workerSpeed": 100, "workerBreak": 15, "workerSnow": 50,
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
    panels.forEach { $0.orderOut(nil) }
    panels.removeAll()
    screens.removeAll()
    views.removeAll()
    for screen in displays {
      let model = Snow(screen.frame.size, bank: bank)
      model.density(level)
      model.wind = wind
      model.snowDuration = CGFloat(duration("snowDuration"))
      model.iceDuration = CGFloat(duration("iceDuration"))
      if previewRemaining > 0 {
        model.snowDuration = 15
        model.iceDuration = 15
      }
      for desktop in [true, false] {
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
        view.lights = prefs.bool(forKey: "lights")
        view.setLighting(prefs.bool(forKey: "bright"), blink: blink)
        view.worker.settings = workerSettings
        view.janitor = !desktop && prefs.bool(forKey: "janitor")
        view.icicles = prefs.bool(forKey: "icicles")
        if desktop {
          view.frost.duration = previewRemaining > 0 ? 15 : CGFloat(duration("frostDuration"))
          view.frost.configure(view.layer!, enabled: prefs.bool(forKey: "frost"), time: model.time)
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
      [weak self] _ in self?.wakeScan()
    }
  }

  private func wakeScan() {
    guard !suspended else { return }
    refresh = 0
    activeUntil = CACurrentMediaTime() + 0.5
    if let timer, timer.timeInterval > 0.04 { schedule(1 / 30.0) }
  }

  private func updateActivity() {
    if suspended {
      timer?.invalidate()
      timer = nil
      panels.forEach { $0.orderOut(nil) }
    } else {
      refresh = 0
      views.forEach { $0.restartMotion = true }
      panels.forEach { $0.orderFrontRegardless() }
      run()
    }
  }

  func run() {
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
      nextPowerCheck = now + 15
    }
    let down = NSEvent.pressedMouseButtons & 1 == 1
    let moving = down && (!wasDown || mouse != NSEvent.mouseLocation)
    if down { mouse = NSEvent.mouseLocation }
    let released = wasDown && !down
    wasDown = down
    if now >= refresh || moving || released {
      let force = refresh == 0 || moving || released
      if let list = tracker.windowList(bank: bank, now: now, force: force) {
        if tracker.changed { activeUntil = now + 0.5 }
        if tracker.changed || force || !bank.sweeps.isEmpty {
          for (_, view) in screens {
            let before = view.snow.ledges
            let previous = view.snow.surfaces
            view.sync(list)
            if previous != view.snow.surfaces || !bank.sweeps.isEmpty {
              for edge in before { view.setNeedsDisplay(edge.paintBounds) }
              for edge in view.snow.ledges { view.setNeedsDisplay(edge.paintBounds) }
            }
          }
        }
      }
      refresh = now + mode.scanInterval(saving: saving, moving: moving, active: now < activeUntil)
    }
    let elapsed = now - last
    let dt = min(elapsed, 0.2)
    var animate = down || now < activeUntil || previewRemaining > 0 || mode == .quality
    var hasScene = false
    for (desktop, overlay) in screens {
      let visible = desktop.window?.occlusionState.contains(.visible) == true
      let snow = desktop.snow
      hasScene = hasScene || visible || !snow.ledges.isEmpty
      // Core Animation runs independently. Keep the collision resolution at 30 Hz
      // even when we wake less often to submit batches of particle trajectories.
      let steps = visible ? max(1, Int((dt * 30).rounded())) : 1
      for _ in 0..<steps {
        if snow.tick(visible ? dt / CGFloat(steps) : min(elapsed, 1), simulateFlakes: visible) {
          for edge in snow.changedEdges { overlay.setNeedsDisplay(edge.paintBounds) }
        }
      }
      if visible {
        if elapsed > 0.2 { desktop.restartMotion = true }
        desktop.animateDesktop(quality: mode == .quality)
      } else {
        desktop.restartMotion = true
      }
      if previewRemaining <= 0 { overlay.clean(dt) }
      overlay.animateFalls(dt)
      animate = animate || overlay.hasFalls || overlay.worker.job != nil
    }
    if previewRemaining > 0 {
      previewRemaining -= dt
      if previewRemaining <= 0 { applySpeed() }
    }
    last = now
    if animate { schedule(1 / 30.0) }
    else if hasScene { schedule(saving ? 0.125 : 0.1) }
    else { schedule(saving ? 0.75 : 0.5) }
  }

  @objc func selectPower(_ sender: NSMenuItem) {
    mode = PowerMode(rawValue: sender.tag) ?? .automatic
    prefs.set(mode.rawValue, forKey: "powerMode")
    nextPowerCheck = 0
    views.forEach { $0.restartMotion = true }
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
    let power = menu.addItem(withTitle: NSLocalizedString("Energy Use", comment: ""), action: nil, keyEquivalent: "")
    let choices = NSMenu(title: power.title)
    power.submenu = choices
    for option in PowerMode.allCases {
      let entry = choices.addItem(withTitle: option.title, action: #selector(selectPower(_:)), keyEquivalent: "")
      entry.target = self
      entry.tag = option.rawValue
      entry.state = mode == option ? .on : .off
    }
    for (i, title) in [NSLocalizedString("Light Snow", comment: ""), NSLocalizedString("Snowfall", comment: ""), NSLocalizedString("Blizzard", comment: "")].enumerated() {
      let it = item(title, #selector(change(_:)))
      it.tag = i
      it.state = i == level ? .on : .off
    }
    menu.addItem(.separator())
    item(NSLocalizedString("Wind", comment: ""), #selector(breeze)).state = wind ? .on : .off
    item(NSLocalizedString("Holiday Lights", comment: ""), #selector(garland)).state = prefs.bool(forKey: "lights") ? .on : .off
    let brightness = item(NSLocalizedString("Bright Lights", comment: ""), #selector(effect(_:)))
    brightness.representedObject = "bright"
    brightness.state = prefs.bool(forKey: "bright") ? .on : .off
    let root = menu.addItem(withTitle: NSLocalizedString("Light Patterns", comment: ""), action: nil, keyEquivalent: "")
    let options = NSMenu(title: root.title)
    root.submenu = options
    for (name, key, labels) in [
      (NSLocalizedString("Pattern", comment: ""), "pattern", Blink.Pattern.allCases.map(\.title)),
      (NSLocalizedString("Speed", comment: ""), "tempo", [NSLocalizedString("Slow", comment: ""), NSLocalizedString("Medium", comment: ""), NSLocalizedString("Fast", comment: ""), NSLocalizedString("Very Fast", comment: "")]),
      (NSLocalizedString("Contrast", comment: ""), "contrast", [NSLocalizedString("Soft", comment: ""), NSLocalizedString("Medium Contrast", comment: ""), NSLocalizedString("High", comment: "")]),
    ] {
      if options.numberOfItems > 0 { options.addItem(.separator()) }
      options.addItem(withTitle: name, action: nil, keyEquivalent: "").isEnabled = false
      for (index, title) in labels.enumerated() {
        let choice = options.addItem(
          withTitle: title, action: #selector(setBlink(_:)), keyEquivalent: "")
        choice.target = self
        choice.tag = index
        choice.representedObject = key
        choice.state = prefs.integer(forKey: key) == index ? .on : .off
      }
    }
    menu.addItem(.separator())
    for (name, key) in [
      (NSLocalizedString("Icicles", comment: ""), "icicles"), (NSLocalizedString("Desktop Frost", comment: ""), "frost"),
    ] {
      let entry = item(name, #selector(effect(_:)))
      entry.representedObject = key
      entry.state = prefs.bool(forKey: key) ? .on : .off
    }
    menu.addItem(.separator())
    let toggleWorker = item(NSLocalizedString("Janitor", comment: ""), #selector(effect(_:)))
    toggleWorker.representedObject = "janitor"
    toggleWorker.state = prefs.bool(forKey: "janitor") ? .on : .off
    let controls = menu.addItem(withTitle: NSLocalizedString("Janitor Settings", comment: ""), action: nil, keyEquivalent: "")
    let settings = NSMenu(title: controls.title)
    controls.submenu = settings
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
    for (name, key) in [
      (NSLocalizedString("Snow Buildup Time", comment: ""), "snowDuration"),
      (NSLocalizedString("Frost Growth Time", comment: ""), "frostDuration"), (NSLocalizedString("Icicle Growth Time", comment: ""), "iceDuration"),
    ] {
      let root = menu.addItem(withTitle: name, action: nil, keyEquivalent: "")
      let options = NSMenu(title: name)
      root.submenu = options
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
    _ = item(NSLocalizedString("Grow Everything in 15 Seconds", comment: ""), #selector(preview))
    _ = item(NSLocalizedString("Restart Frost and Icicle Growth", comment: ""), #selector(resetGrowth))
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
    for (_, overlay) in screens { overlay.needsDisplay = true }
    refresh = 0
  }
  @objc func preview() {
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
    views.forEach { $0.snow.density(level) }
  }
  @objc func breeze() {
    prefs.set(!wind, forKey: "wind")
    views.forEach { $0.snow.wind = wind; $0.restartMotion = true }
  }
  @objc func garland() {
    let on = !prefs.bool(forKey: "lights")
    prefs.set(on, forKey: "lights")
    views.forEach { $0.lights = on }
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
      case "frost" where view.desktop:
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
