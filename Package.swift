// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "wifi-menubar-info",
    platforms: [.macOS(.v27)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.10.1"),
    ],
    targets: [
        .target(name: "WiFiMenuBarInfoCore"),
        .executableTarget(
            name: "wifi-menubar-info",
            dependencies: ["WiFiMenuBarInfoCore", .product(name: "Sparkle", package: "Sparkle")]
        ),
        .testTarget(name: "WiFiMenuBarInfoCoreTests", dependencies: ["WiFiMenuBarInfoCore"]),
    ]
)
