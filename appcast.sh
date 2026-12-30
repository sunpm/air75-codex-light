#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

archive=air75-macos-arm64.zip
version=$(plutil -extract CFBundleShortVersionString raw -o - Info.plist)
account=$(plutil -extract CFBundleIdentifier raw -o - Info.plist)
url="https://github.com/sunpm/air75-codex-light/releases/download/v$version/"
private_key=
if [[ "${GITHUB_ACTIONS:-}" == true ]]; then
    private_key=${SPARKLE_PRIVATE_ED_KEY:?未配置 SPARKLE_PRIVATE_ED_KEY}
    unset SPARKLE_PRIVATE_ED_KEY
fi

sparkle_sign() {
    local tool="dist/sparkle/bin/$1"
    shift
    if [[ -n "$private_key" ]]; then
        printf '%s\n' "$private_key" | "$tool" --ed-key-file - "$@"
    else
        "$tool" --account "$account" "$@"
    fi
}

# Only the ZIP being released belongs in the feed generator's input directory.
release=$(mktemp -d)
trap 'rm -rf "$release"' EXIT
cp "dist/$archive" "$release/"
sparkle_sign generate_appcast --download-url-prefix "$url" "$release"
feed="$release/appcast.xml"
sparkle_sign sign_update --verify "$feed"
signature=$(xmllint --xpath 'string(//enclosure/@*[local-name()="edSignature"])' "$feed")
if [[ -z "$signature" ]]; then
    echo "更新包没有签名，请核对 Sparkle 私钥和应用内公钥。" >&2
    exit 1
fi
sparkle_sign sign_update --verify "$release/$archive" "$signature"
mv "$feed" dist/appcast.xml
