# Agent guidance

`README.md` covers what the app does and how to build it.

- The owner may be using the Mac you run on. Do not launch or install the app, or trigger its Location prompt, without asking first.
- Run the app only from the bundle that `scripts/bundle.sh` builds. `swift run` has no Info.plist, so the Location prompt cannot appear.
- After a change to the menu bar text, run `scripts/render-menubar-text.sh`, look at both images in `docs/`, and commit them.
- Never put a real network name, MAC address, or IP address in the repo.
- The layout is settled: the network name on one line and the details on one line below it. A network name can be any string, so never split it or assume it has spaces.
- A missing network name does not mean the Mac is disconnected. macOS also hides it when the app has no Location access.
- Logic that needs no AppKit or CoreWLAN goes in `Sources/WiFiMenuBarInfoCore`, with tests.
