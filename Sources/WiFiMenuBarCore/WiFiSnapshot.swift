/// One reading of the Wi-Fi interface. A value the system did not report is nil.
public struct WiFiSnapshot: Equatable, Sendable {
    public enum Standard: Equatable, Sendable {
        case a, b, g, n, ac, ax, be
    }

    public struct Channel: Equatable, Sendable {
        public var number: Int
        public var bandGHz: String?
        public var widthMHz: Int?

        public init(number: Int, bandGHz: String? = nil, widthMHz: Int? = nil) {
            self.number = number
            self.bandGHz = bandGHz
            self.widthMHz = widthMHz
        }
    }

    public var isPoweredOn: Bool
    /// macOS also reports nil here when the app has no Location permission.
    public var networkName: String?
    public var signalDBm: Int?
    public var noiseDBm: Int?
    public var linkRateMbps: Double?
    public var channel: Channel?
    public var standard: Standard?
    public var ipAddress: String?

    /// CoreWLAN reports a missing signal, noise or rate as 0, which this turns into nil.
    public init(
        isPoweredOn: Bool, networkName: String? = nil, signalDBm: Int? = nil, noiseDBm: Int? = nil,
        linkRateMbps: Double? = nil, channel: Channel? = nil, standard: Standard? = nil, ipAddress: String? = nil
    ) {
        self.isPoweredOn = isPoweredOn
        self.networkName = networkName.flatMap { $0.isEmpty ? nil : $0 }
        self.signalDBm = signalDBm.flatMap { $0 < 0 ? $0 : nil }
        self.noiseDBm = noiseDBm.flatMap { $0 < 0 ? $0 : nil }
        self.linkRateMbps = linkRateMbps.flatMap { $0 > 0 ? $0 : nil }
        self.channel = channel
        self.standard = standard
        self.ipAddress = ipAddress
    }
}

public enum WiFiState: Equatable, Sendable {
    /// The Mac has no Wi-Fi interface.
    case unavailable
    case off
    case notConnected
    case connected(WiFiSnapshot)

    /// A missing network name says nothing about the connection, because it is also missing
    /// without Location permission. A signal or a link rate exists only while connected.
    public init(_ snapshot: WiFiSnapshot?) {
        guard let snapshot else { self = .unavailable; return }
        if !snapshot.isPoweredOn {
            self = .off
        } else if snapshot.networkName != nil || snapshot.signalDBm != nil || snapshot.linkRateMbps != nil {
            self = .connected(snapshot)
        } else {
            self = .notConnected
        }
    }
}
