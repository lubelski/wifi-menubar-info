import AppKit
import ServiceManagement
import WiFiMenuBarInfoCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation {
    private static let pollInterval: TimeInterval = 4

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let reader = WiFiReader()
    private let updater = AppUpdater()
    private var events: WiFiEvents?
    private var location: LocationPermission?
    private var timer: Timer?

    /// Nil until the first reading arrives.
    private var state: WiFiState?
    private var rateWidth = RateWidth()
    private var shownText: MenuBarText?
    private var isReading = false
    private var needsAnotherRead = false

    private let problemItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let locationItem = NSMenuItem(
        title: "Network Name Needs Location Access…", action: #selector(allowLocation), keyEquivalent: "")
    private let updateItem = NSMenuItem(
        title: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "", action: #selector(toggleOpenAtLogin), keyEquivalent: "")
    private var detailItems: [(detail: MenuDetail, item: NSMenuItem)] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Menu bar managers can use the label to tell items apart, so a label that changed with
        // each reading would look like a new item each time. The readings go in the value.
        statusItem.button?.setAccessibilityLabel("Wi-Fi")
        statusItem.autosaveName = "wifi-menubar-info"
        statusItem.menu = makeMenu()
        location = LocationPermission { [weak self] in self?.locationPermissionChanged() }
        events = WiFiEvents { [weak self] in
            Task { @MainActor in self?.refresh() }
        }
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(stopPolling), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(startPolling), name: NSWorkspace.didWakeNotification, object: nil)
        startPolling()
    }

    // MARK: - Reading

    @objc private func startPolling() {
        stopPolling()
        let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        timer.tolerance = 1
        // The common modes include the one that runs while a menu is open.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        refresh()
    }

    @objc private func stopPolling() {
        timer?.invalidate()
        timer = nil
    }

    /// Reads the interface and updates the text and the menu. A call during a read causes one
    /// more read after it, so a burst of events cannot pile up.
    private func refresh() {
        guard !isReading else { needsAnotherRead = true; return }
        isReading = true
        Task {
            repeat {
                needsAnotherRead = false
                let state = WiFiState(await reader.read())
                self.state = state
                rateWidth.update(for: state)
                updateButton(state)
                updateMenu()
            } while needsAnotherRead
            isReading = false
        }
    }

    private func locationPermissionChanged() {
        Task {
            // A connection made before the permission was granted might not see the name.
            await reader.reconnect()
            refresh()
        }
    }

    private func updateButton(_ state: WiFiState) {
        guard let button = statusItem.button else { return }
        button.setAccessibilityValue(state.accessibilityValue)
        let text = MenuBarText(state: state, rateDigits: rateWidth.digits)
        guard text != shownText else { return }
        shownText = text
        button.image = MenuBarDrawing.image(for: text)
    }

    // MARK: - Menu

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self

        // With no action, AppKit shows this one as disabled.
        menu.addItem(problemItem)
        menu.addItem(locationItem)
        for detail in MenuDetail.allCases {
            let item = NSMenuItem(title: "", action: #selector(copyDetail), keyEquivalent: "")
            item.toolTip = "Click to copy"
            detailItems.append((detail, item))
            menu.addItem(item)
        }

        menu.addItem(.separator())
        menu.addItem(loginItem)
        menu.addItem(NSMenuItem(title: "Wi-Fi Settings…", action: #selector(openWiFiSettings), keyEquivalent: ""))
        if updater.isAvailable { menu.addItem(updateItem) }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate), keyEquivalent: "q"))
        return menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        updateLoginItem()
        updateMenu()
        refresh()
    }

    /// Changes the items in place, which also works while the menu is open.
    private func updateMenu() {
        let problem = state.map(\.problem) ?? "Reading Wi-Fi…"
        problemItem.title = problem ?? ""
        problemItem.isHidden = problem == nil
        locationItem.isHidden = location?.isMissing != true

        for (detail, item) in detailItems {
            let value = state.flatMap(detail.value)
            item.isHidden = value == nil
            item.title = "\(detail.label): \(value ?? "")"
            item.representedObject = value
        }
    }

    private func updateLoginItem() {
        let status = SMAppService.mainApp.status
        loginItem.title = status == .requiresApproval ? "Open at Login (Needs Approval…)" : "Open at Login"
        loginItem.state = switch status {
        case .enabled: .on
        case .requiresApproval: .mixed
        default: .off
        }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        item !== updateItem || updater.canCheck
    }

    // MARK: - Actions

    @objc private func copyDetail(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }

    @objc private func allowLocation() {
        location?.requestOrOpenSettings()
    }

    @objc private func toggleOpenAtLogin() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled: try service.unregister()
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
            default: try service.register()
            }
        } catch {
            NSApp.activate()
            NSAlert(error: error).runModal()
        }
    }

    @objc private func checkForUpdates() {
        // Sparkle's window would open behind other apps, since this app is never in front.
        NSApp.activate()
        updater.checkForUpdates()
    }

    @objc private func openWiFiSettings() {
        openSettingsPane("com.apple.wifi-settings-extension")
    }
}
