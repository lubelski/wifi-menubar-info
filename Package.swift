// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "wifi-menubar-info",
    platforms: [.macOS(.v27)],
    targets: [
        .target(name: "WiFiMenuBarInfoCore"),
        .executableTarget(name: "wifi-menubar-info", dependencies: ["WiFiMenuBarInfoCore"]),
        .testTarget(name: "WiFiMenuBarInfoCoreTests", dependencies: ["WiFiMenuBarInfoCore"]),
    ]
)
