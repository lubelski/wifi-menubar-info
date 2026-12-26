import Foundation
import Sparkle
import WiFiMenuBarInfoCore

/// Keeps the app up to date with Sparkle. This is the only file that imports Sparkle.
///
/// Only a release build updates itself. `scripts/release.sh` writes the feed address and the
/// public signing key into Info.plist. A build without them, such as one from
/// `scripts/bundle.sh` alone, has no updater, so a development copy is never replaced.
@MainActor
final class AppUpdater {
    private let controller: SPUStandardUpdaterController?
    private let delegate = Delegate()

    init(info: [String: Any]? = Bundle.main.infoDictionary) {
        controller = AppUpdates.hasFeed(info)
            ? SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: delegate, userDriverDelegate: nil)
            : nil
    }

    /// Whether this build can update itself.
    var isAvailable: Bool { controller != nil }

    /// False while a check is already running.
    var canCheck: Bool { controller?.updater.canCheckForUpdates ?? false }

    /// Checks now and shows Sparkle's own windows with the result.
    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }

    private final class Delegate: NSObject, SPUUpdaterDelegate {
        /// Sparkle normally installs a downloaded update when the app quits. A menu bar app
        /// stays open for weeks, so install and relaunch as soon as the update is ready. The
        /// app keeps nothing in memory that a relaunch would lose.
        func updater(
            _ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
            immediateInstallationBlock immediateInstallHandler: @escaping () -> Void
        ) -> Bool {
            immediateInstallHandler()
            return true
        }
    }
}
