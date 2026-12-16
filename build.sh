#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
name="Total Jingle Bells"
app="$name.app"
icons=".build/AppIcon.iconset"
mkdir -p "$icons" "$app/Contents/MacOS" "$app/Contents/Resources"
for size in 16 32 128 256 512; do
    base="$icons/icon_${size}x${size}"
    sips -Z "$size" Assets/AppIcon.png --out "$base.png" >/dev/null
    sips -Z "$((size * 2))" Assets/AppIcon.png --out "$base@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/AppIcon.icns"
for arch in x86_64 arm64; do
    xcrun swiftc -module-cache-path "$PWD/.build/modules" -O -whole-module-optimization -target "$arch-apple-macosx12.0" Sources/*.swift -o ".build/Snow-$arch"
done
cp -R Resources/*.lproj "$app/Contents/Resources/"
cp Info.plist "$app/Contents/"
lipo -create .build/Snow-x86_64 .build/Snow-arm64 -output "$app/Contents/MacOS/$name"
codesign --force --sign - "$app"
codesign --verify --strict --all-architectures "$app"
lipo -info "$app/Contents/MacOS/$name"
