# wifi-menubar-info

<img src="docs/icon.png" width="128" alt="The wifi-menubar-info app icon: a long white bar over a shorter, fainter one, to the left of a white Wi-Fi symbol, on a blue background">

A small macOS menu bar app that shows the name of your Wi-Fi network, with the signal and link rate below it.

<img src="docs/menubar.png" width="480" alt="The menu bar item on a light and a dark menu bar: Maple Street Upstairs, with 93% - 573 Mbps in smaller text below it">

Click it for more, such as the channel, noise, and IP address. Click a row to copy its value.

## Install

You need macOS 27 and a Mac with Apple silicon.

1. Download the zip from the [latest release](https://github.com/structuralists/wifi-menubar-info/releases/latest) and unzip it.
2. Move the app to Applications and open it.
3. Allow Location access when macOS asks.

To start it with your Mac, turn on Open at Login in its menu. The app keeps itself up to date.

## Why it asks for Location access

macOS shares the network name only with apps that have Location access. The app uses it only to read that name, and never asks for your location. It sends nothing about you or your network anywhere. It contacts GitHub to check for updates, and nothing else.

Without the permission, the menu bar shows "Wi-Fi" in place of the name.

## Development

[DEVELOPMENT.md](DEVELOPMENT.md) covers building from source, how the display works, and releases.

## License

MIT. See [LICENSE](LICENSE).
