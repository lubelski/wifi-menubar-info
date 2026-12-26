# wifi-menubar-info

<img src="docs/icon.png" width="128" alt="The wifi-menubar-info app icon: white Wi-Fi arcs above a long bar and a shorter, fainter bar, on a blue background">

A small macOS menu bar app that shows the name of your Wi-Fi network, with the signal and link rate in smaller text below it.

<img src="docs/menubar-text.png" width="640" alt="The menu bar text on light and dark menu bars: a network name over 93% 573 Mbps, then other kinds of network name, no Location access, not connected, and Wi-Fi off">

The name sets the width. Under a short name, the details drop "Mbps" to stay narrow. Only a very long name is cut off.

The menu lists the network name, signal, noise, link rate, channel, Wi-Fi standard, and IP address. Click a row to copy its value. The menu also has Open at Login and a shortcut to Wi-Fi Settings.

## Location access

macOS shares the network name only with apps that have Location access, so wifi-menubar-info asks for it on first launch. It uses the permission only to read the network name and never asks for your location. It sends nothing anywhere.

Without the permission, the menu bar shows "Wi-Fi" in place of the name, and the menu has an item to allow access.

## Signal percent

The percentage is a straight line from 0% at -100 dBm to 100% at -30 dBm. There is no official formula, so other apps show different numbers.

## Build

Requires macOS 27, Apple silicon, and Xcode.

```sh
./scripts/bundle.sh                # builds build/wifi-menubar-info.app
./scripts/bundle.sh --install      # moves it to ~/Applications and launches it
./scripts/render-menubar-text.sh   # redraws the menu bar images in docs/
./scripts/render-icon.sh           # redraws the app icon and docs/icon.png
swift test
```

macOS ties the Location permission to the app's signature. `bundle.sh` signs with a fixed certificate when it finds one, so the permission survives a rebuild. The comments in the script say which certificate. An ad hoc build has to ask again.

`docs/name-sizes.png` compares sizes for the network name. The size in use is `nameSize` in `MenuBarDrawing.swift`.

## License

MIT. See [LICENSE](LICENSE).
