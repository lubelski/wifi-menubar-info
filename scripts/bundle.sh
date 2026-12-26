#!/usr/bin/env bash
# Builds build/wifi-menubar-info.app. Pass --install to move it to ~/Applications and launch it.
#
# Environment, all optional:
#   WIFI_MENUBAR_INFO_VERSION           The version to show, such as 1.2.0. Defaults to the latest
#                                       v* tag, or 0.1 without one.
#   WIFI_MENUBAR_INFO_FEED_URL          The Sparkle feed. Set by scripts/release.sh, together with
#   WIFI_MENUBAR_INFO_PUBLIC_KEY        the public key that updates are signed with. A build
#                                       without these two never updates itself.
#   WIFI_MENUBAR_INFO_SIGNING_IDENTITY  The signing identity. See "Sign" below for the default.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

# SwiftPM looks in the keychain for a GitHub login when it downloads Sparkle, which can open a
# prompt and hang a build with no one at the Mac. The download is public, so skip the lookup.
swift build --disable-keychain -c release --arch arm64
BIN="$(swift build --disable-keychain -c release --arch arm64 --show-bin-path)/wifi-menubar-info"

APP="build/wifi-menubar-info.app"
EXECUTABLE="$APP/Contents/MacOS/wifi-menubar-info"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Frameworks"
cp "$BIN" "$EXECUTABLE"

# Sparkle, the updater. SwiftPM builds it next to the binary but does not know about app bundles,
# so copy it in and tell the binary where to find it.
ditto "$(dirname "$BIN")/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
install_name_tool -add_rpath @executable_path/../Frameworks "$EXECUTABLE"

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

# The version comes from the latest release tag. The build number is the number of commits, which
# only grows on main. Sparkle compares build numbers to find a newer build.
LATEST_TAG="$(git describe --tags --abbrev=0 --match 'v*' 2>/dev/null || true)"
VERSION="${WIFI_MENUBAR_INFO_VERSION:-${LATEST_TAG#v}}"
VERSION="${VERSION:-0.1}"
BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || echo 1)"

UPDATER_KEYS=""
if [[ -n "${WIFI_MENUBAR_INFO_FEED_URL:-}" && -n "${WIFI_MENUBAR_INFO_PUBLIC_KEY:-}" ]]; then
  UPDATER_KEYS="<key>SUFeedURL</key><string>$WIFI_MENUBAR_INFO_FEED_URL</string>
  <key>SUPublicEDKey</key><string>$WIFI_MENUBAR_INFO_PUBLIC_KEY</string>
  <key>SUEnableAutomaticChecks</key><true/>
  <key>SUAutomaticallyUpdate</key><true/>"
fi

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
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>LSMinimumSystemVersion</key><string>$MIN_OS</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSLocationUsageDescription</key><string>$LOCATION_REASON</string>
  <key>NSLocationWhenInUseUsageDescription</key><string>$LOCATION_REASON</string>
  $UPDATER_KEYS
</dict>
</plist>
PLIST

# Sign. The identity is the first of these that exists:
#   1. WIFI_MENUBAR_INFO_SIGNING_IDENTITY, when it is set.
#   2. A Developer ID Application certificate in the keychain, which notarization needs.
#   3. The self-signed "mac-os-agent development" certificate on the maintainer's Mac.
#   4. Ad hoc.
# With any of the first three, macOS keeps the Location grant from an earlier build that had the
# same identity.
IDENTITY="${WIFI_MENUBAR_INFO_SIGNING_IDENTITY:-}"
if [[ -z "$IDENTITY" ]]; then
  IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Developer ID Application/ { print $2; exit }')"
fi
if [[ -z "$IDENTITY" ]]; then
  IDENTITY="-"
  if security find-certificate -c "mac-os-agent development" >/dev/null 2>&1; then
    IDENTITY="mac-os-agent development"
  fi
fi
SIGN=(codesign --force --sign "$IDENTITY")
if [[ "$IDENTITY" == *"Developer ID Application"* ]]; then
  # Notarization needs the hardened runtime and a secure timestamp.
  SIGN+=(--options runtime --timestamp)
fi

# Sparkle's helpers are signed one at a time, innermost first, as its documentation says.
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
"${SIGN[@]}" "$SPARKLE/Versions/B/XPCServices/Installer.xpc"
"${SIGN[@]}" --preserve-metadata=entitlements "$SPARKLE/Versions/B/XPCServices/Downloader.xpc"
"${SIGN[@]}" "$SPARKLE/Versions/B/Autoupdate"
"${SIGN[@]}" "$SPARKLE/Versions/B/Updater.app"
"${SIGN[@]}" "$SPARKLE"
# Under the hardened runtime, macOS refuses Location access without this entitlement and never
# shows the prompt.
"${SIGN[@]}" --entitlements Resources/wifi-menubar-info.entitlements "$APP"
codesign --verify --deep --strict "$APP"
if [[ "$IDENTITY" == "-" ]]; then
  echo "Signed ad hoc. macOS will ask for Location access again after each build."
else
  echo "Signed with \"$IDENTITY\""
fi
echo "Built $APP, version $VERSION ($BUILD_NUMBER)"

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
