# Development

## Build from source

You need macOS 27, Apple silicon, and Xcode with Swift 6.4 or later.

```sh
git clone https://github.com/structuralists/wifi-menubar-info.git
cd wifi-menubar-info
./scripts/bundle.sh --install
```

This puts the app in `~/Applications` and opens it. A copy built this way does not update itself.

## Scripts

```sh
./scripts/bundle.sh                # builds build/wifi-menubar-info.app
./scripts/bundle.sh --install      # moves it to ~/Applications and launches it
./scripts/render-menubar-text.sh   # redraws the menu bar images in docs/
./scripts/render-icon.sh           # redraws the app icon and docs/icon.png
swift test
```

## Signing and Location access

macOS ties the Location permission to the app's signature. `scripts/bundle.sh` signs with a Developer ID certificate if your keychain has one. Otherwise the app is signed ad hoc, and macOS asks again after each rebuild. To keep the permission, set `WIFI_MENUBAR_INFO_SIGNING_IDENTITY` to the name of a code signing certificate in your keychain.

Without the permission, the menu has an item to allow access.

## Menu bar text

<img src="docs/menubar-text.png" width="640" alt="The menu bar text on light and dark menu bars: a network name over 93% - 573 Mbps, then other kinds of network name, no Location access, not connected, and Wi-Fi off">

The name sets the width. Under a short name, the details drop "Mbps" to stay narrow. Only a very long name is cut off.

`docs/name-sizes.png` compares sizes for the network name. The size in use is `nameSize` in `MenuBarDrawing.swift`.

## Menu

The menu lists the network name, signal, noise, link rate, channel, Wi-Fi standard, and IP address. Click a row to copy its value. The menu also has Open at Login, a shortcut to Wi-Fi Settings, and, in a downloaded release, Check for Updates.

## Signal percent

The percentage is a straight line from 0% at -100 dBm to 100% at -30 dBm. There is no official formula, so other apps show different numbers.

## Releases

`scripts/release.sh <version>` builds, notarizes, and publishes a GitHub Release with the zipped app and `appcast.xml`, the feed that installed copies update from with [Sparkle](https://sparkle-project.org). The top of the script lists the one-time setup.

Each version is published as a prerelease first. A separate workstation starts it and lets the release before update itself to it. Only then does the script make it the latest release, which is where installed copies look. If that fails, or no answer comes within 10 minutes, the script removes the prerelease and its tag and exits with an error.

```sh
scripts/release.sh --check          # says whether this Mac can release, changes nothing
scripts/release.sh 1.2.0 --dry-run  # builds the files into build/release, publishes nothing
scripts/release.sh 1.2.0 --without-start-check  # publishes at once, when the workstation is not there
```
