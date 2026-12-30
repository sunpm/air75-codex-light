#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bundle="dist/Air75 Codex Light.app"
icons="dist/AppIcon.iconset"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources" "$bundle/Contents/Frameworks" "$icons"

./sparkle.sh
ditto dist/sparkle/Sparkle.framework "$bundle/Contents/Frameworks/Sparkle.framework"
cp dist/sparkle/LICENSE "$bundle/Contents/Resources/LICENSE-Sparkle"

for size in 16 32 128 256 512; do
    sips -z "$size" "$size" Assets/AppIcon.png --out "$icons/icon_${size}x${size}.png" >/dev/null
    sips -z "$((size*2))" "$((size*2))" Assets/AppIcon.png --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$bundle/Contents/Resources/AppIcon.icns"
swiftc -O -target arm64-apple-macosx13.0 -F dist/sparkle \
    -Xlinker -rpath -Xlinker '@executable_path/../Frameworks' ./*.swift -o "$bundle/Contents/MacOS/Air75"
swiftc -O -target arm64-apple-macosx13.0 -D CLI main.swift Air75.swift Effects.swift Sessions.swift -o dist/air75
cp Info.plist "$bundle/Contents/"
codesign --force --sign - "$bundle"
codesign --verify --deep --strict "$bundle"
cp UPDATING.md Bluetooth.md LICENSE-capslight dist/
sed 's|src="Assets/|src="https://raw.githubusercontent.com/sunpm/air75-codex-light/main/Assets/|g' README.md > dist/README.md
cd dist
# Sparkle.framework relies on symlinks for its versioned bundle layout.
zip -q -X -y -r -FS air75-macos-arm64.zip "Air75 Codex Light.app" air75 README.md UPDATING.md Bluetooth.md LICENSE-capslight
