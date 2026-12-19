import AppKit
import IOKit.ps

enum PowerMode: Int, CaseIterable {
  case automatic, economy, quality, ultra

  var title: String {
    switch self {
    case .automatic: return NSLocalizedString("Automatic", comment: "")
    case .economy: return NSLocalizedString("Energy Saver", comment: "")
    case .ultra: return NSLocalizedString("Ultra Saver (20 fps)", comment: "")
    case .quality: return NSLocalizedString("Maximum Quality", comment: "")
    }
  }

  func conservesPower(onBattery: Bool, lowPower: Bool) -> Bool {
    self == .ultra || self == .economy || (self == .automatic && (onBattery || lowPower))
  }

  // Only the desktop clock is limited. Sweeping, dragging and falling
  // debris keep their original cadence on the separate overlay.
  func desktopRate(thermal: ProcessInfo.ThermalState) -> Int {
    if thermal == .critical || thermal == .serious || self == .ultra { return 20 }
    return 0  // Native Core Animation clock, no per-frame timer.
  }

  func scanInterval(saving: Bool, moving: Bool, active: Bool, idle: Double = 0) -> Double {
    if moving { return 0 }
    if active || self == .quality { return 0.1 }
    // Bound the lag for programmatic window changes even without input.
    if idle >= 15 { return saving ? 1.2 : 0.8 }
    if idle >= 4 { return saving ? 0.8 : 0.5 }
    return saving ? 0.6 : 0.35
  }

  static func onBattery() -> Bool {
    guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
          let source = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return false }
    return source as String == kIOPSBatteryPowerValue
  }
}

// Let the compositor interpolate motion between collisions. Only replace a path
// when it expires, the flake respawns/wraps, or simulation and wall time diverge.
final class Particle {
  let layer = CALayer()
  private var phase: CGFloat = -1
  private var previousX: CGFloat = 0
  private var renewAt: CGFloat = 0

  func update(_ flake: Flake, time: CGFloat, wind: Bool, force: Bool, quality: Bool) {
    let respawned = phase != flake.phase
    let wrapped = abs(previousX - flake.x) > 10
    previousX = flake.x
    guard force || respawned || wrapped || time >= renewAt else { return }
    if respawned {
      phase = flake.phase
      let d = flake.radius * 2.2
      layer.bounds = CGRect(x: 0, y: 0, width: d, height: d)
      layer.opacity = Float(0.32 + flake.radius * 0.22)
    }
    let path = CGMutablePath()
    path.move(to: CGPoint(x: flake.x, y: flake.y))
    // Equally timed segments keep the vertical speed constant.
    let segments = 64 + Int(phase * 3)
    let step = 0.125
    for i in 1...segments {
      path.addLine(to: flake.position(at: time + CGFloat(i) * step, from: time, wind: wind))
    }
    let motion = CAKeyframeAnimation(keyPath: "position")
    motion.path = path
    motion.calculationMode = .linear
    motion.duration = Double(segments) * step
    if !quality {
      motion.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 30, preferred: 30)
    }
    renewAt = time + motion.duration - 0.2
    layer.position = path.currentPoint
    layer.add(motion, forKey: "flight")
  }
}
