#!/usr/bin/env bash
# Redraws the app icon's artwork, Resources/AppIcon.icon/Assets/signal.png, and the picture of
# the icon in docs/icon.png. Run it after changing scripts/icon/main.swift or the icon's colors
# in icon.json. bundle.sh compiles the icon itself.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

xcrun swiftc -o "$WORK/render-icon" scripts/icon/main.swift
"$WORK/render-icon" Resources/AppIcon.icon/Assets/signal.png

# The README's picture, drawn by Icon Composer's own renderer with the system's glass.
ICTOOL="$DEVELOPER_DIR/../Applications/Icon Composer.app/Contents/Executables/ictool"
"$ICTOOL" "$PWD/Resources/AppIcon.icon" --export-image --output-file "$PWD/docs/icon.png" \
  --platform macOS --rendition Default --width 256 --height 256 --scale 2 >/dev/null
echo "Drew Resources/AppIcon.icon and docs/icon.png"
