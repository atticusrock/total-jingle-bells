import AppKit

// The visible list supplies stacking order. The all-windows list is only for
// retaining deposits on minimized windows and other Spaces.
func displayRects() -> [CGRect] {
  let screens = NSScreen.screens
  let top = screens.first?.frame.maxY ?? 0
  return screens.map {
    CGRect(x: $0.frame.minX, y: top - $0.frame.maxY, width: $0.frame.width, height: $0.frame.height)
  }
}

func visibleSurfaces(
  _ rows: [[String: Any]], excluding pid: Int32, displays: [CGRect] = displayRects()
) -> [Surface] {
  rows.compactMap { row in
    guard let layer = row[kCGWindowLayer as String] as? Int, layer >= 0,
      layer <= NSWindow.Level.floating.rawValue,
      let owner = row[kCGWindowOwnerPID as String] as? Int32, owner != pid,
      let id = row[kCGWindowNumber as String] as? Int,
      let bounds = row[kCGWindowBounds as String] as? NSDictionary,
      let frame = CGRect(dictionaryRepresentation: bounds), frame.width > 1, frame.height > 1,
      (row[kCGWindowAlpha as String] as? Double ?? 1) > 0
    else { return nil }
    // Floating, screen-sized overlay panels can be visually transparent even
    // with a window alpha of 1. Normal maximized windows still occlude snow.
    if layer == NSWindow.Level.floating.rawValue && displays.contains(frame) { return nil }
    return Surface(
      id: id, frame: frame, collects: layer == 0 && frame.width >= 80 && frame.height >= 40)
  }
}

// Check minimized windows and other Spaces less frequently than the visible stack.
final class WindowTracker {
  private var previous: [Surface] = []
  private var missing = Set<Int>()
  private var checkClosed: Double = 0
  private(set) var changed = false

  func windowList(bank: SnowBank, now: Double, force: Bool) -> [Surface]? {
    guard
      let rows = CGWindowListCopyWindowInfo(
        [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
    else { return nil }
    return update(rows, bank: bank, now: now, force: force, displays: displayRects()) {
      CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID)
        as? [[String: Any]]
    }
  }

  func update(_ rows: [[String: Any]], bank: SnowBank, now: Double, force: Bool,
              displays: [CGRect], allWindows: () -> [[String: Any]]?) -> [Surface]? {
    let windows = visibleSurfaces(rows, excluding: getpid(), displays: displays)
    // Keep the last scene if menu tracking temporarily replaces the window stack.
    if windows != previous, rows.contains(where: {
      ($0[kCGWindowLayer as String] as? Int) == NSWindow.Level.popUpMenu.rawValue
    }), previous.contains(where: { old in old.collects && !windows.contains { $0.id == old.id } }) {
      changed = false
      return nil
    }
    missing.subtract(windows.map(\.id))
    changed = windows != previous
    let audit = now >= checkClosed
    if !changed && !force && !audit { return nil }
    previous = windows
    if audit { checkClosed = now + 1 }
    var live = Set(windows.map(\.id))
    if !audit {
      live.formUnion(bank.drifts.keys)
    } else if bank.drifts.keys.contains(where: { !live.contains($0) }) {
      if let all = allWindows() {
        live.formUnion(all.compactMap { $0[kCGWindowNumber as String] as? Int })
        // Require two independent audits before discarding an absent window.
        let absent = Set(bank.drifts.keys).subtracting(live)
        live.formUnion(absent.subtracting(missing))
        missing = absent.subtracting(missing)
      } else {
        live.formUnion(bank.drifts.keys)
      }
    }
    bank.observe(windows, live: live, now: now)
    return windows
  }
}
