// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "wifi-menubar",
    platforms: [.macOS(.v27)],
    targets: [
        .target(name: "WiFiMenuBarCore"),
        .executableTarget(name: "wifi-menubar", dependencies: ["WiFiMenuBarCore"]),
        .testTarget(name: "WiFiMenuBarCoreTests", dependencies: ["WiFiMenuBarCore"]),
    ]
)
