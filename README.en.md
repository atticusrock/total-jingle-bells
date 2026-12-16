# Total Jingle Bells 1.22

[Русский](README.ru.md) · [Download DMG](https://github.com/atticusrock/total-jingle-bells/releases/latest) · [MIT](LICENSE)

## Getting started

On macOS 12 or later, open the DMG, drag **Total Jingle Bells** to **Applications**, eject the disk image and launch the app. Click the snowflake in the menu bar. There is no Dock icon. The interface follows your macOS language preferences. To override them, select English or Russian for the app in **Language & Region** and relaunch it.

> **If macOS can’t verify the developer on first launch**, dismiss the warning. If you trust the download source, go to **System Settings → Privacy & Security**. Scroll down to **Total Jingle Bells**, click **Open Anyway**, then click **Open** to confirm. [Apple’s instructions](https://support.apple.com/en-us/102445)

The app is ad hoc signed and has not been notarized by Apple. macOS may block a downloaded copy. You can build it locally using the instructions below.

## Try it in 15 seconds

Leave a gap above a window. Choose **Grow Everything in 15 Seconds** to resume snowfall, turn on frost and icicles, and restart all three effects. Your usual growth times return after the preview. The snow, frost and ice stay in place.

Shake the window by its title bar. Snow scatters across other windows, collects at the bottom of the display and melts. Icicles break off, spin and shatter. To repeat the effect, set **Snow Buildup Time → In 15 seconds**. This changes accumulation without speeding up falling flakes.

## Snow, ice and frost

- Choose **Light Snow**, **Snowfall** or **Blizzard**. Toggle wind or pause the whole scene.
- Snow settles on exposed window edges. Covering a window hides its snow. Moving the front window away reveals it again. Closing a window clears its snow. Minimizing preserves it if macOS keeps the window ID.
- Set separate growth times from 15 seconds to 3 hours. Snow defaults to 15 minutes, icicles to 10 minutes and frost to 3 hours. Changing the speed preserves accumulated snow.
- **Restart Frost and Icicle Growth** leaves snow in place. Toggle desktop frost off and on to clear the crystals. Frost also restarts when the display layout changes.

## Janitor

Turn on **Janitor** and leave about 60 points of space above a wide window. The janitor waits for the preview to finish. Each display has its own janitor who visits exposed snowy edges in rotation. If another window interrupts a sweep, the janitor can return to the missed section later. Fresh snow starts collecting immediately.

**Janitor Settings** lets you adjust sweeping speed (0.5× to 2×), breaks (every 5 to 60 seconds or never) and the minimum snow cover for a new job (10% to 100%). The defaults are 1×, 15 seconds and 50%. Icicles alone do not trigger sweeping.

![Janitor sweeping and taking a break](Janitor.png)

For a quick look at the five different breaks, choose **Breaks → Every 5 seconds**. The janitor shuffles the routines without repeating the same one twice in a row.

![Squat dance and arm wave](Dances.gif)

## Holiday lights

Lights run around the desktop behind windows and the Dock. **Bright Lights** adds larger bulbs and a colored glow. **Light Patterns** offers alternating bulbs, a clockwise chase, independent twinkling or a steady glow. Choose one of four speeds and three contrast levels. Settings persist between launches.

## Energy use

**Automatic** checks stationary windows less often on battery power or in Low Power Mode. **Energy Saver** also does this on mains power. **Maximum Quality** checks more frequently and removes the 30 fps cap on falling snow. Dragged windows are tracked every frame. Animation pauses when the screen turns off or the session locks. A manual pause survives wake-up.

## Window tracking

The app reads window geometry through Core Graphics without recording the screen. It approximates windows as rectangles and treats full-display floating panels as transparent overlays. Unusual shapes or opaque panels can cause visual mismatches. Automatic window tiling can trigger the shake gesture.

## Build and test

With Xcode command line tools installed, run `./build.sh` to create an ad hoc signed universal app for Intel and Apple Silicon. To build the DMG, run `./package.sh` with Python 3 and pip installed. It installs ds-store and mac-alias locally under `.build/dmgtools`. Eject any previous image first.

Run these checks after building.

```sh
mkdir -p .build
swiftc -module-cache-path "$PWD/.build/modules" Sources/Snow.swift Sources/Sweep.swift Sources/Ice.swift Sources/IceFall.swift Sources/Lights.swift Sources/Windows.swift Sources/Hakken.swift Sources/Janitor.swift Sources/Power.swift Tests/main.swift -o .build/tests
.build/tests
python3 Tests/localization.py
```
