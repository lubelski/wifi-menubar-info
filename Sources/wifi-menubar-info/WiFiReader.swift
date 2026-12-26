import CoreWLAN
import Foundation
import WiFiMenuBarInfoCore

/// Reads the Wi-Fi interface through CoreWLAN. It has its own queue because each value is a
/// call to a system service, which can be slow right after the Mac wakes.
actor WiFiReader {
    private let queue = DispatchSerialQueue(label: "dev.lubelski.wifi-menubar-info.reader")
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private var client = CWWiFiClient()

    /// Starts over with a new connection to the system's Wi-Fi service.
    func reconnect() {
        client = CWWiFiClient()
    }

    /// Returns nil when there is no Wi-Fi interface.
    func read() -> WiFiSnapshot? {
        // The connection may have ended for good, so try a new one before giving up.
        if client.interface() == nil { reconnect() }
        guard let interface = client.interface() else { return nil }
        guard interface.powerOn() else { return WiFiSnapshot(isPoweredOn: false) }
        return WiFiSnapshot(
            isPoweredOn: true,
            networkName: interface.ssid(),
            signalDBm: interface.rssiValue(),
            noiseDBm: interface.noiseMeasurement(),
            linkRateMbps: interface.transmitRate(),
            channel: interface.wlanChannel().map(WiFiSnapshot.Channel.init),
            standard: WiFiSnapshot.Standard(interface.activePHYMode()),
            ipAddress: interface.interfaceName.flatMap(ipv4Address)
        )
    }
}

extension WiFiSnapshot.Channel {
    init(_ channel: CWChannel) {
        let band: String? = switch channel.channelBand {
        case .band2GHz: "2.4"
        case .band5GHz: "5"
        case .band6GHz: "6"
        default: nil
        }
        let width: Int? = switch channel.channelWidth {
        case .width20MHz: 20
        case .width40MHz: 40
        case .width80MHz: 80
        case .width160MHz: 160
        default: nil
        }
        self.init(number: channel.channelNumber, bandGHz: band, widthMHz: width)
    }
}

extension WiFiSnapshot.Standard {
    init?(_ mode: CWPHYMode) {
        switch mode {
        case .mode11a: self = .a
        case .mode11b: self = .b
        case .mode11g: self = .g
        case .mode11n: self = .n
        case .mode11ac: self = .ac
        case .mode11ax: self = .ax
        case .mode11be: self = .be
        default: return nil
        }
    }
}

private func ipv4Address(ofInterface name: String) -> String? {
    var first: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&first) == 0, let first else { return nil }
    defer { freeifaddrs(first) }
    for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
        let entry = pointer.pointee
        guard let address = entry.ifa_addr, address.pointee.sa_family == UInt8(AF_INET),
              String(cString: entry.ifa_name) == name else { continue }
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count),
                          nil, 0, NI_NUMERICHOST) == 0 else { continue }
        return host.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
    }
    return nil
}
