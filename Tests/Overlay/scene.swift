// Appended to the application types by Tests/Overlay/run.sh.
let app = NSApplication.shared
for display in NSScreen.screens {
  let model = Snow(display.frame.size)
  let view = SnowView(screen:display,mainHeight:display.frame.height,model:model,desktop:false)
  let front = Surface(id:1, frame:CGRect(x:235,y:132,width:198,height:180))
  let back = Surface(id:2, frame:CGRect(x:100,y:140,width:640,height:400))
  let lower = Surface(id:3, frame:CGRect(x:90,y:450,width:800,height:240))
  let area = CGRect(x:0,y:0,width:960,height:560)
  for windows in [[front,back,lower],[back,front,lower],[lower],[]] {
    model.update(windows)
    for window in windows { model.bank.drifts[window.id]?.grow(8..<(window.frame.width-8),seconds:900,iceDelta:1) }
    for ice in [true,false] {
      view.icicles = ice
      view.invalidateSnow(view.bounds)
      view.updateLayer()
      let full = view.snowImage(in:area)!
      let ctx = CGContext(data:nil,width:full.width,height:full.height,bitsPerComponent:8,bytesPerRow:full.bytesPerRow,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
      ctx.scaleBy(x:view.scale,y:view.scale)
      for strip in view.strips {
        let r = strip.frame
        ctx.draw(strip.contents as! CGImage,in:CGRect(x:r.minX,y:area.height-r.maxY,width:r.width,height:r.height))
      }
      let original=full.dataProvider!.data!
      let composite=ctx.makeImage()!.dataProvider!.data!
      let a = CFDataGetBytePtr(original)!, b = CFDataGetBytePtr(composite)!
      var changed = 0, delta = 0
      let length = full.bytesPerRow * full.height
      for i in 0..<length where a[i] != b[i] {
        changed += 1
        delta = max(delta, abs(Int(a[i]) - Int(b[i])))
      }
      // Permit tiny antialiasing differences at translated edges only.
      print("Windows", windows.count, "ice", ice, "changed", changed, "max delta", delta)
      precondition(changed < length / 1000 && delta <= 4)
      precondition(windows.isEmpty == view.strips.isEmpty)
    }
  }
  print("Compared full and strip pixels at",view.scale)
}
