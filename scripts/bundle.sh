#!/usr/bin/env bash
# Builds build/wifi-menubar-info.app. Pass --install to move it to ~/Applications and launch it.
#
# WIFI_MENUBAR_INFO_SIGNING_IDENTITY, optional, is the signing identity. See "Sign" below for the
# default.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

swift build -c release --arch arm64
BIN="$(swift build -c release --arch arm64 --show-bin-path)/wifi-menubar-info"

APP="build/wifi-menubar-info.app"
EXECUTABLE="$APP/Contents/MacOS/wifi-menubar-info"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$EXECUTABLE"

# SwiftPM writes the deployment target into the binary's SDK field, and macOS then runs the app
# in a compatibility mode for older apps. Stamp the SDK the app was really built with.
MIN_OS=27.0
SDK_VERSION="$(xcrun --sdk macosx --show-sdk-version)"
xcrun vtool -set-build-version macos "$MIN_OS" "$SDK_VERSION" -replace -output "$EXECUTABLE" "$EXECUTABLE"
STAMPED="$(xcrun vtool -show-build "$EXECUTABLE" | awk '$1 == "sdk" { print $2 }')"
if [[ "$STAMPED" != "$SDK_VERSION" ]]; then
  echo "error: the binary is stamped with SDK '$STAMPED', expected '$SDK_VERSION'" >&2
  exit 1
fi

# The app icon. actool compiles the Icon Composer file into Assets.car, which macOS draws with
# the system's glass, and AppIcon.icns, a flat copy for places that read only that.
# scripts/render-icon.sh redraws the artwork.
#
# The paths are absolute because actool hands the work to a daemon, ibtoold, that outlives the
# command. The daemon resolves a relative path against the folder it was started in, which can
# be another project's.
RESOURCES="$PWD/$APP/Contents/Resources"
mkdir -p "$RESOURCES"
ICON_WORK="$(mktemp -d)"
trap 'rm -rf "$ICON_WORK"' EXIT
if ! xcrun actool "$PWD/Resources/AppIcon.icon" --compile "$RESOURCES" \
  --platform macosx --minimum-deployment-target "$MIN_OS" --app-icon AppIcon \
  --output-partial-info-plist "$ICON_WORK/icon.plist" --errors --warnings \
  --output-format human-readable-text >"$ICON_WORK/actool.log" 2>&1; then
  cat "$ICON_WORK/actool.log" >&2
  echo "error: actool failed to compile Resources/AppIcon.icon" >&2
  exit 1
fi
for f in Assets.car AppIcon.icns; do
  if [[ ! -f "$RESOURCES/$f" ]]; then
    echo "error: actool did not produce $f from Resources/AppIcon.icon" >&2
    exit 1
  fi
done

LOCATION_REASON="wifi-menubar-info uses this only to read the name of your Wi-Fi network, which macOS shares only with apps that have Location access."
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>wifi-menubar-info</string>
  <key>CFBundleDisplayName</key><string>wifi-menubar-info</string>
  <key>CFBundleIdentifier</key><string>dev.lubelski.wifi-menubar-info</string>
  <key>CFBundleExecutable</key><string>wifi-menubar-info</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIconName</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>CFBundleVersion</key><string>$(git rev-list --count HEAD 2>/dev/null || echo 1)</string>
  <key>LSMinimumSystemVersion</key><string>$MIN_OS</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSLocationUsageDescription</key><string>$LOCATION_REASON</string>
  <key>NSLocationWhenInUseUsageDescription</key><string>$LOCATION_REASON</string>
</dict>
</plist>
PLIST

# Sign. The identity is WIFI_MENUBAR_INFO_SIGNING_IDENTITY when it is set, or else the
# self-signed "mac-os-agent development" certificate on the maintainer's Mac, so macOS keeps the
# Location grant from an earlier build. Without either one the app is signed ad hoc.
IDENTITY="${WIFI_MENUBAR_INFO_SIGNING_IDENTITY:-}"
if [[ -z "$IDENTITY" ]]; then
  IDENTITY="-"
  if security find-certificate -c "mac-os-agent development" >/dev/null 2>&1; then
    IDENTITY="mac-os-agent development"
  fi
fi
codesign --force --sign "$IDENTITY" "$APP"
codesign --verify --deep --strict "$APP"
if [[ "$IDENTITY" == "-" ]]; then
  echo "Signed ad hoc. macOS will ask for Location access again after each build."
else
  echo "Signed with \"$IDENTITY\""
fi
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
  DEST=~/Applications/wifi-menubar-info.app
  # Stop the running copy and wait for it to exit, so two items never show at once.
  if pkill -x wifi-menubar-info; then
    for _ in {1..50}; do
      pgrep -x wifi-menubar-info >/dev/null || break
      sleep 0.1
    done
    pkill -9 -x wifi-menubar-info || true
  fi
  mkdir -p ~/Applications
  rm -rf "$DEST"
  # Move instead of copy, so only one bundle with this identifier exists.
  mv "$APP" "$DEST"
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST"
  open "$DEST"
  echo "Installed and launched $DEST"
fi
