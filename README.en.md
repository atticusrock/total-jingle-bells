# Total Jingle Bells 1.25

[Русский](README.ru.md) · [Download DMG 1.25](https://github.com/atticusrock/total-jingle-bells/releases/download/v1.25/Total-Jingle-Bells-1.25.dmg) · [MIT](LICENSE)

## Release notes

Version 1.25, build 27 uses Core Animation. The experimental Metal renderer is disabled.

- Snowdrifts and icicles now draw in narrow strips along window edges, reducing memory use while preserving snow density and speed.
- The app checks stationary windows less often and still tracks dragged windows every frame.
- With only the lights enabled, Energy Saver updates the slowest twinkle setting at 20 fps instead of 30. Brightness and timing stay the same.
- Frost skips per-pixel calculations in fully frozen areas. The janitor reuses frames when leaning on the broom and dancing the wave.

In a 15-minute test per version on an Intel MacBook Pro, average resident memory (RSS) fell from 43.07 MiB in 1.24 to 27.79 MiB in 1.25. Light snow and holiday lights ran on one display with frost, icicles and the janitor off. Results vary by setup.

## Getting started

On macOS 12 or later, open the DMG, drag **Total Jingle Bells** to **Applications**, eject the disk image and launch the app. Click the snowflake in the menu bar. There is no Dock icon. The interface follows your macOS language preferences. To override them, select English or Russian for the app in **Language & Region** and relaunch it.

> **If macOS can’t verify the developer on first launch**, dismiss the warning. If you trust the download source, go to **System Settings → Privacy & Security**. Scroll down to **Total Jingle Bells**, click **Open Anyway**, then click **Open** to confirm. [Apple’s instructions](https://support.apple.com/en-us/102445)

The app is ad hoc signed and has not been notarized by Apple. macOS may block a downloaded copy.

## Try it in 15 seconds

Leave a gap above a window. Choose **Grow Everything in 15 Seconds** to resume snowfall, turn on frost and icicles, and restart all three effects. Your usual growth times return after the preview. The snow, frost and ice stay in place.

Shake the window by its title bar. Snow scatters across other windows, collects at the bottom of the display and melts. Icicles break off, spin and shatter. To repeat the effect, set **Snow Buildup Time → In 15 seconds**. This changes accumulation without speeding up falling flakes.

## Snow, ice and frost

- Choose **Light Snow**, **Snowfall** or **Blizzard**. Toggle wind or pause the whole scene.
- Snow settles on exposed window edges. Covering a window hides its snow. Moving the front window away reveals it again. Closing a window clears its snow. Minimizing preserves it if macOS keeps the window ID.
- Set separate growth times from 15 seconds to 3 hours. Snow defaults to 15 minutes, icicles to 10 minutes and frost to 3 hours. Changing the speed preserves accumulated snow.
- **Restart Frost and Icicle Growth** leaves snow in place. Toggle desktop frost off and on to clear the crystals. Frost also restarts when the display layout changes.

## Janitor

Choose **Janitor Settings → Janitor** and leave about 60 points of space above a wide window. The janitor waits for the preview to finish. Each display has its own janitor who visits exposed snowy edges in rotation. If another window interrupts a sweep, the janitor can return to the missed section later. Fresh snow starts collecting immediately.

**Janitor Settings** lets you adjust sweeping speed (0.5× to 2×), breaks (every 5 to 60 seconds or never) and the minimum snow cover for a new job (10% to 100%). The defaults are 1×, 15 seconds and 50%. Icicles alone do not trigger sweeping.

![Janitor sweeping and taking a break](Janitor.png)

For a quick look at the five different breaks, choose **Breaks → Every 5 seconds**. The janitor shuffles the routines without repeating the same one twice in a row.

![Squat dance and arm wave](Dances.gif)

## Snowflake menu

Pause effects, switch snow or lights on and off, run the 15-second preview, select displays or choose a power mode from the main menu. **Snow and Drifts** groups snowfall intensity, wind and snow buildup. **Frost and Icicles** groups both switches, growth times and the reset command. **Light Settings** and **Janitor Settings** contain the remaining controls.

## Lights only and display selection

Turn on **Holiday Lights** and uncheck **Snow and Window Effects**. This hides snow, frost, ice and the janitor while keeping their preferences. Choose a snow density to turn them back on. **Displays** lets you select individual monitors. Changing the display selection restarts frost growth.

## Holiday lights

Lights run around the desktop behind windows and the Dock. **Bright Lights** adds larger bulbs and a colored glow. **Light Settings → Pattern** offers alternating bulbs, a clockwise chase, independent twinkling or a steady glow. Choose one of four speeds and three contrast levels. Settings persist between launches.

## Energy use

**Automatic** checks stationary windows less often on battery power or in Low Power Mode. **Energy Saver** also does this on mains power and synchronizes the lights and snow at up to 30 fps. **Ultra Saver (20 fps)** can reduce smoothness. When macOS reports serious or critical thermal pressure, desktop animations temporarily switch to 20 fps until the Mac cools down. **Maximum Quality** checks more frequently and removes the 30 fps cap on falling snow. Dragged windows are tracked every frame. Animation pauses when the screen turns off or the session locks. A manual pause survives wake-up.

## Window tracking

The app reads window geometry through Core Graphics without recording the screen. It approximates windows as rectangles and treats full-display floating panels as transparent overlays. Unusual shapes or opaque panels can cause visual mismatches. Automatic window tiling can trigger the shake gesture.
