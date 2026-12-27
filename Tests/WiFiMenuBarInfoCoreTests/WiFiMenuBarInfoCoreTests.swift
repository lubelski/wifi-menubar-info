import Testing
@testable import WiFiMenuBarInfoCore

private let example = WiFiSnapshot(
    isPoweredOn: true, networkName: "Example", signalDBm: -35, noiseDBm: -95, linkRateMbps: 573,
    channel: .init(number: 44, bandGHz: "5", widthMHz: 80), standard: .ax, ipAddress: "192.0.2.10")

private func snapshot(_ change: (inout WiFiSnapshot) -> Void) -> WiFiSnapshot {
    var copy = example
    change(&copy)
    return copy
}

@Test(arguments: [(-120, 0), (-100, 0), (-65, 50), (-36, 91), (-30, 100), (-10, 100)])
func percentMapping(dBm: Int, percent: Int) {
    #expect(signalPercent(dBm: dBm) == percent)
}

@Test func percentNeverFallsAsSignalRises() {
    let percents = (-110 ... -20).map(signalPercent(dBm:))
    #expect(percents == percents.sorted())
}

@Test func states() {
    #expect(WiFiState(nil) == .unavailable)
    #expect(WiFiState(WiFiSnapshot(isPoweredOn: false)) == .off)
    // On and not joined: zeros, and possibly a channel.
    let idle = WiFiSnapshot(isPoweredOn: true, signalDBm: 0, noiseDBm: 0, linkRateMbps: 0, channel: .init(number: 1))
    #expect(WiFiState(idle) == .notConnected)
}

@Test func missingNameIsStillConnected() {
    let unnamed = snapshot { $0.networkName = nil }
    #expect(WiFiState(unnamed) == .connected(unnamed))
    let text = MenuBarText(state: WiFiState(unnamed))
    #expect(text.name == "Wi-Fi")
    #expect(text.details == MenuBarText(state: WiFiState(example)).details)
}

@Test func connectedText() {
    let text = MenuBarText(state: WiFiState(example))
    #expect(text.name == "Example")
    #expect(text.details.map(\.text) == ["93% - 573 Mbps", "93% - 573"])
}

@Test(arguments: [(WiFiState.off, "Off"), (.notConnected, "Not Connected"), (.unavailable, "Unavailable")])
func problemText(state: WiFiState, details: String) {
    let text = MenuBarText(state: state)
    #expect(text.name == "Wi-Fi")
    #expect(text.details.map(\.text) == [details])
}

@Test(arguments: [
    ("Two Words", "Two Words"), ("☕️ 👨‍👩‍👧 café", "☕️ 👨‍👩‍👧 café"), ("東京の無線", "東京の無線"),
    ("line\nbreak\t", "line break "), ("  ", "Wi-Fi"),
])
func anyNetworkNameStaysOnOneLine(name: String, shown: String) {
    #expect(MenuBarText(state: WiFiState(snapshot { $0.networkName = name })).name == shown)
}

@Test func missingReadingsAreLeftOut() {
    func details(_ change: (inout WiFiSnapshot) -> Void) -> [String] {
        MenuBarText(state: .connected(snapshot(change))).details.map(\.text)
    }
    #expect(details { $0.signalDBm = nil } == ["573 Mbps", "573"])
    #expect(details { $0.linkRateMbps = nil } == ["93%", "93%"])
    #expect(details { $0.signalDBm = nil; $0.linkRateMbps = nil } == ["Connected", "Connected"])
}

@Test func reservedWidthDoesNotDependOnTheDigits() {
    let weak = WiFiState(snapshot { $0.signalDBm = -96; $0.linkRateMbps = 6 })
    #expect(MenuBarText(state: weak).details.map(\.widest) == ["100% - 000 Mbps", "100% - 000"])
    #expect(MenuBarText(state: WiFiState(example)).details.map(\.widest) == ["100% - 000 Mbps", "100% - 000"])
}

@Test func rateWidthGrowsAndStaysUntilDisconnected() {
    var width = RateWidth()
    width.update(for: WiFiState(example))
    #expect(width.digits == 3)
    width.update(for: WiFiState(snapshot { $0.linkRateMbps = 1201 }))
    #expect(width.digits == 4)
    width.update(for: WiFiState(example))
    #expect(width.digits == 4)
    width.update(for: .notConnected)
    #expect(width.digits == 3)
}

@Test func menuDetailValues() {
    let state = WiFiState(example)
    #expect(MenuDetail.allCases.map { $0.value(in: state) } == [
        "Example", "93% (-35 dBm)", "-95 dBm (SNR 60 dB)", "573 Mbps", "44 (5 GHz, 80 MHz wide)",
        "Wi-Fi 6 (802.11ax)", "192.0.2.10",
    ])
}

@Test func menuDetailsWithoutAValueAreLeftOut() {
    let bare = WiFiState(WiFiSnapshot(isPoweredOn: true, signalDBm: -50))
    #expect(MenuDetail.allCases.filter { $0.value(in: bare) != nil } == [.signal])
    #expect(MenuDetail.allCases.allSatisfy { $0.value(in: .off) == nil })
}

@Test func sixGigahertzIsWiFi6E() {
    let state = WiFiState(snapshot { $0.channel?.bandGHz = "6" })
    #expect(MenuDetail.standard.value(in: state) == "Wi-Fi 6E (802.11ax)")
}

@Test func accessibilityValues() {
    #expect(WiFiState(example).accessibilityValue == "Example, signal 93 percent, 573 megabits per second")
    #expect(WiFiState.off.accessibilityValue == "Off")
    #expect(WiFiState.notConnected.accessibilityValue == "Not Connected")
}

@Test func onlyABuildWithAFeedAndAKeyUpdatesItself() {
    #expect(AppUpdates.hasFeed(["SUFeedURL": "https://example.com/appcast.xml", "SUPublicEDKey": "key"]))
    #expect(!AppUpdates.hasFeed(["SUFeedURL": "https://example.com/appcast.xml"]))
    #expect(!AppUpdates.hasFeed(["SUFeedURL": "", "SUPublicEDKey": "key"]))
    #expect(!AppUpdates.hasFeed(nil))
}
