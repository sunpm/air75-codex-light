#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p dist/sparkle
version=2.11.2
archive="dist/Sparkle-$version.tar.xz"
checksum=5bf1bedbee125ed4de7fa2499969976ba5bd8e2a5bd0c2e3a6ad8757178ac528
if [[ ! -f "$archive" ]]; then
    curl -fsSL --retry 3 "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-$version.tar.xz" -o "$archive.part"
    mv "$archive.part" "$archive"
fi
echo "$checksum  $archive" | shasum -a 256 -c -
tar -xf "$archive" -C dist/sparkle ./Sparkle.framework ./bin/generate_keys ./bin/generate_appcast ./bin/sign_update ./LICENSE
