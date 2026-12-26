/// A row at the top of the menu.
public enum MenuDetail: CaseIterable, Sendable {
    case networkName, signal, noise, linkRate, channel, standard, ipAddress

    public var label: String {
        switch self {
        case .networkName: "Network"
        case .signal: "Signal"
        case .noise: "Noise"
        case .linkRate: "Link Rate"
        case .channel: "Channel"
        case .standard: "Standard"
        case .ipAddress: "IP Address"
        }
    }

    /// The row's value, or nil when there is none and the row should not be shown.
    public func value(in state: WiFiState) -> String? {
        guard case .connected(let snapshot) = state else { return nil }
        switch self {
        case .networkName:
            return snapshot.networkName
        case .signal:
            return snapshot.signalDBm.map { "\(signalPercent(dBm: $0))% (\($0) dBm)" }
        case .noise:
            guard let noise = snapshot.noiseDBm else { return nil }
            guard let signal = snapshot.signalDBm else { return "\(noise) dBm" }
            return "\(noise) dBm (SNR \(signal - noise) dB)"
        case .linkRate:
            return snapshot.linkRateMbps == nil ? nil : "\(Format.rate(snapshot)) Mbps"
        case .channel:
            guard let channel = snapshot.channel else { return nil }
            let extras = [channel.bandGHz.map { "\($0) GHz" }, channel.widthMHz.map { "\($0) MHz wide" }].compactMap(\.self)
            return extras.isEmpty ? "\(channel.number)" : "\(channel.number) (\(extras.joined(separator: ", ")))"
        case .standard:
            return snapshot.standard.map { Format.standard($0, bandGHz: snapshot.channel?.bandGHz) }
        case .ipAddress:
            return snapshot.ipAddress
        }
    }
}

extension WiFiState {
    /// The line at the top of the menu when there are no details to list.
    public var problem: String? {
        switch self {
        case .unavailable: "No Wi-Fi Interface"
        case .off: "Wi-Fi Is Off"
        case .notConnected: "Wi-Fi Is Not Connected"
        case .connected: nil
        }
    }

    /// The state in words, for VoiceOver, which first reads the item's label, "Wi-Fi".
    public var accessibilityValue: String {
        guard case .connected(let snapshot) = self else {
            return MenuBarText(state: self).details.first?.text ?? ""
        }
        var parts: [String] = []
        if let name = snapshot.networkName { parts.append(name) }
        if let signal = snapshot.signalDBm { parts.append("signal \(signalPercent(dBm: signal)) percent") }
        if snapshot.linkRateMbps != nil { parts.append("\(Format.rate(snapshot)) megabits per second") }
        return parts.joined(separator: ", ")
    }
}

enum Format {
    static let missing = "–"

    static func percent(_ snapshot: WiFiSnapshot) -> String {
        snapshot.signalDBm.map { "\(signalPercent(dBm: $0))%" } ?? "\(missing)%"
    }

    static func rate(_ snapshot: WiFiSnapshot) -> String {
        snapshot.linkRateMbps.map { "\(Int($0.rounded()))" } ?? missing
    }

    static func standard(_ standard: WiFiSnapshot.Standard, bandGHz: String?) -> String {
        switch standard {
        case .a: "802.11a"
        case .b: "802.11b"
        case .g: "802.11g"
        case .n: "Wi-Fi 4 (802.11n)"
        case .ac: "Wi-Fi 5 (802.11ac)"
        case .ax: bandGHz == "6" ? "Wi-Fi 6E (802.11ax)" : "Wi-Fi 6 (802.11ax)"
        case .be: "Wi-Fi 7 (802.11be)"
        }
    }
}
