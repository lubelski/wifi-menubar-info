import AppKit
import CoreLocation

/// macOS gives the network name only to apps with Location permission. This asks for that
/// permission and never asks for a location.
@MainActor
final class LocationPermission: NSObject, @MainActor CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private let onChange: () -> Void
    private var hasAsked = false

    init(onChange: @escaping () -> Void) {
        self.onChange = onChange
        super.init()
        manager.delegate = self
    }

    private var isUndetermined: Bool { manager.authorizationStatus == .notDetermined }

    var isMissing: Bool { [.notDetermined, .denied, .restricted].contains(manager.authorizationStatus) }

    /// Shows the system's prompt if the user has not answered it yet. After that only System
    /// Settings can change the answer, so this opens it there.
    func requestOrOpenSettings() {
        if isUndetermined {
            ask()
        } else {
            openSettingsPane("com.apple.settings.PrivacySecurity.extension?Privacy_LocationServices")
        }
    }

    private func ask() {
        hasAsked = true
        // An app without windows is in the background, where macOS may hold the prompt back.
        NSApp.activate()
        manager.requestWhenInUseAuthorization()
    }

    /// Core Location also calls this once at launch, when the real status is known.
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if isUndetermined && !hasAsked { ask() }
        onChange()
    }
}

@MainActor
func openSettingsPane(_ pane: String) {
    guard let url = URL(string: "x-apple.systempreferences:\(pane)") else { return }
    NSWorkspace.shared.open(url)
}
