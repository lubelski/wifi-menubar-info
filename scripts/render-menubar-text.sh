#!/usr/bin/env bash
# Draws the menu bar text with the app's own code, on light and dark menu bars, without opening
# a window. It uses stand-in network names. It writes to docs/, or to the folder given:
#   menubar.png       the usual case, for the README
#   menubar-text.png  every state and several kinds of network name
#   name-sizes.png    the network name at each candidate size
# The last two show the pixels of a Retina display, enlarged 3 times. It also prints each item's width.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

swift build --target WiFiMenuBarInfoCore >/dev/null
BIN="$(swift build --show-bin-path)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
OUT="${1:-docs}"
mkdir -p "$OUT"

xcrun swiftc -target arm64-apple-macosx27.0 -I "$BIN/Modules" -I "$BIN" -o "$WORK/render" \
  "$BIN/WiFiMenuBarInfoCore.o" Sources/wifi-menubar-info/MenuBarDrawing.swift scripts/menubar-text/main.swift
"$WORK/render" "$OUT"
