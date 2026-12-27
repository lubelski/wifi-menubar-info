import Foundation

/// The text in the menu bar: the network name, and the details on one line below it.
public struct MenuBarText: Equatable, Sendable {
    /// One way to write the details line.
    public struct Details: Equatable, Sendable {
        public var text: String
        /// The widest text this form is expected to hold. The drawing leaves room for it, so
        /// the item keeps its width while the digits change.
        public var widest: String

        public init(_ text: String, widest: String? = nil) {
            self.text = text
            self.widest = widest ?? text
        }
    }

    /// Stands in for the network name when there is none, or when macOS does not share it.
    public static let placeholder = "Wi-Fi"

    public var name: String
    /// The same details, longest form first. The drawing uses the longest one that is no wider
    /// than the name.
    public var details: [Details]

    public init(state: WiFiState, rateDigits: Int = RateWidth.minimumDigits) {
        name = Self.placeholder
        switch state {
        case .unavailable: details = [Details("Unavailable")]
        case .off: details = [Details("Off")]
        case .notConnected: details = [Details("Not Connected")]
        case .connected(let snapshot):
            if let networkName = snapshot.networkName { name = Self.singleLine(networkName) }
            let percent = Format.percent(snapshot)
            let rate = Format.rate(snapshot)
            let widest = "100% - " + String(repeating: "0", count: rateDigits)
            details = [
                Details(Self.joined(percent, rate.map { "\($0) Mbps" }), widest: "\(widest) Mbps"),
                Details(Self.joined(percent, rate), widest: widest),
            ]
        }
    }

    /// Leaves out a reading that is missing. A stand-in dash would run into the one between them.
    private static func joined(_ percent: String?, _ rate: String?) -> String {
        let readings = [percent, rate].compactMap(\.self)
        return readings.isEmpty ? "Connected" : readings.joined(separator: " - ")
    }

    /// A network name can hold any characters, line breaks included.
    private static func singleLine(_ name: String) -> String {
        let breaking = CharacterSet.controlCharacters.subtracting(CharacterSet(charactersIn: "\u{200D}")).union(.newlines)
        let line = String(String.UnicodeScalarView(name.unicodeScalars.map { breaking.contains($0) ? " " : $0 }))
        return line.allSatisfy(\.isWhitespace) ? placeholder : line
    }
}

/// How many digits to leave room for in the link rate. It grows when a faster rate appears and
/// stays there until the connection ends, so a rate that moves between 865 and 1201 Mbps does
/// not keep resizing the item.
public struct RateWidth: Equatable, Sendable {
    public static let minimumDigits = 3
    public private(set) var digits = minimumDigits

    public init() {}

    public mutating func update(for state: WiFiState) {
        guard case .connected(let snapshot) = state else { digits = Self.minimumDigits; return }
        digits = max(digits, Format.rate(snapshot)?.count ?? 0)
    }
}
