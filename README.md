# wifi-menubar-info

<img src="docs/icon.png" width="128" alt="The wifi-menubar-info app icon: a long white bar over a shorter, fainter one, to the left of a white Wi-Fi symbol, on a blue background">

A small macOS menu bar app that shows the name of your Wi-Fi network, with the signal and link rate in smaller text below it.

<img src="docs/menubar-text.png" width="640" alt="The menu bar text on light and dark menu bars: a network name over 93% - 573 Mbps, then other kinds of network name, no Location access, not connected, and Wi-Fi off">

The name sets the width. Under a short name, the details drop "Mbps" to stay narrow. Only a very long name is cut off.

The menu lists the network name, signal, noise, link rate, channel, Wi-Fi standard, and IP address. Click a row to copy its value. The menu also has Open at Login and a shortcut to Wi-Fi Settings.

## Location access

macOS shares the network name only with apps that have Location access, so wifi-menubar-info asks for it on first launch. It uses the permission only to read the network name and never asks for your location. It sends nothing anywhere.

Without the permission, the menu bar shows "Wi-Fi" in place of the name, and the menu has an item to allow access.

## Signal percent

The percentage is a straight line from 0% at -100 dBm to 100% at -30 dBm. There is no official formula, so other apps show different numbers.

## Install

There is no download yet, so build it from source. It needs macOS 27, Apple silicon, and Xcode with Swift 6.4 or later.

```sh
git clone https://github.com/lubelski/wifi-menubar-info.git
cd wifi-menubar-info
./scripts/bundle.sh --install
```

This puts the app in `~/Applications` and opens it.

## Development

```sh
./scripts/bundle.sh                # builds build/wifi-menubar-info.app
./scripts/bundle.sh --install      # moves it to ~/Applications and launches it
./scripts/render-menubar-text.sh   # redraws the menu bar images in docs/
./scripts/render-icon.sh           # redraws the app icon and docs/icon.png
swift test
```

macOS ties the Location permission to the app's signature. By default the app is signed ad hoc, so macOS asks again after each rebuild. To keep the permission, set `WIFI_MENUBAR_INFO_SIGNING_IDENTITY` to the name of a code signing certificate in your keychain.

`docs/name-sizes.png` compares sizes for the network name. The size in use is `nameSize` in `MenuBarDrawing.swift`.

## License

MIT. See [LICENSE](LICENSE).
