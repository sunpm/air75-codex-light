#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bundle="dist/Air75 Codex Light.app"
mkdir -p "$bundle/Contents/MacOS"
swiftc -O -target arm64-apple-macosx13.0 ./*.swift -o dist/air75
cp dist/air75 "$bundle/Contents/MacOS/Air75"
cp Info.plist "$bundle/Contents/"
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"
cp README.md Bluetooth.md LICENSE-capslight dist/
cd dist
zip -q -X -r air75-macos-arm64.zip "Air75 Codex Light.app" air75 README.md Bluetooth.md LICENSE-capslight
