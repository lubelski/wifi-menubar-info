import CoreWLAN

/// Calls `onChange` when macOS reports a change to the Wi-Fi connection. The calls arrive on a
/// queue that CoreWLAN picks. The app also polls, so an event that never comes only means the
/// text changes a few seconds later.
final class WiFiEvents: NSObject, CWEventDelegate {
    private let onChange: @Sendable () -> Void

    init(onChange: @escaping @Sendable () -> Void) {
        self.onChange = onChange
        super.init()
        let client = CWWiFiClient.shared()
        client.delegate = self
        for event: CWEventType in [.powerDidChange, .ssidDidChange, .linkDidChange, .linkQualityDidChange] {
            do {
                try client.startMonitoringEvent(with: event)
            } catch {
                NSLog("wifi-menubar-info: no events of type \(event.rawValue): \(error.localizedDescription)")
            }
        }
    }

    func powerStateDidChangeForWiFiInterface(withName interfaceName: String) { onChange() }
    func ssidDidChangeForWiFiInterface(withName interfaceName: String) { onChange() }
    func linkDidChangeForWiFiInterface(withName interfaceName: String) { onChange() }
    func linkQualityDidChangeForWiFiInterface(withName interfaceName: String, rssi: Int, transmitRate: Double) { onChange() }
    func clientConnectionInterrupted() { onChange() }
}
