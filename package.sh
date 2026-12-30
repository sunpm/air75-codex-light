#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bundle="dist/Air75 Codex Light.app"
icons="dist/AppIcon.iconset"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources" "$icons"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" Assets/AppIcon.png --out "$icons/icon_${size}x${size}.png" >/dev/null
    sips -z "$((size*2))" "$((size*2))" Assets/AppIcon.png --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$bundle/Contents/Resources/AppIcon.icns"
swiftc -O -target arm64-apple-macosx13.0 ./*.swift -o dist/air75
cp dist/air75 "$bundle/Contents/MacOS/Air75"
cp Info.plist "$bundle/Contents/"
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"
cp README.md Bluetooth.md LICENSE-capslight dist/
cd dist
zip -q -X -r air75-macos-arm64.zip "Air75 Codex Light.app" air75 README.md Bluetooth.md LICENSE-capslight
