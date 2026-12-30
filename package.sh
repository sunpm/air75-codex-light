#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bundle="dist/Air75 Signal.app"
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
verify=(--verify --strict)
if [[ -n "${MACOS_SIGNING_KEYCHAIN:-}" ]]; then
    signing=(--keychain "$MACOS_SIGNING_KEYCHAIN" --sign "Air75 Signal Release" --timestamp=none)
    # macOS 按签名证书识别授权过的应用。同名证书也不能替换原证书。
    verify+=(-R='certificate leaf = H"B7B640C381957DCD76621441559FC4352ABC572C"')
    codesign --force "${signing[@]}" --identifier com.sunpm.air75-signal.cli dist/air75
    codesign "${verify[@]}" dist/air75
else
    signing=(--sign -)
fi
codesign --force "${signing[@]}" "$bundle"
codesign "${verify[@]}" --deep "$bundle"
cp UPDATING.md Bluetooth.md LICENSE-capslight dist/
sed 's|src="Assets/|src="https://raw.githubusercontent.com/sunpm/air75-signal/main/Assets/|g' README.md > dist/README.md
cd dist
# Sparkle.framework relies on symlinks for its versioned bundle layout.
zip -q -X -y -r -FS air75-macos-arm64.zip "Air75 Signal.app" air75 README.md UPDATING.md Bluetooth.md LICENSE-capslight
