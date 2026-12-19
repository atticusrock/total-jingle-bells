#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
d=.build/overlay-test
mkdir -p "$d"
sed '/^let app = NSApplication.shared/,$d; s/private var strips/var strips/' Sources/main.swift > "$d/main.swift"
cat Tests/Overlay/scene.swift >> "$d/main.swift"
swiftc -O -module-cache-path .build/modules Sources/{About,Janitor,Ice,IceFall,Snow,Hakken,Sweep,Power,Windows,Lights}.swift "$d/main.swift" -o "$d/compare"
"$d/compare"
