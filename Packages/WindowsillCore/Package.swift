// swift-tools-version: 6.0
// WindowsillCore holds every piece of logic that doesn't need AppKit or Metal:
// weather mapping, scene direction, Dock geometry, accumulation. It must stay
// Foundation-only so its tests run fast with `swift test` on any platform.
import PackageDescription

let package = Package(
    name: "WindowsillCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "WindowsillCore", targets: ["WindowsillCore"])
    ],
    targets: [
        .target(
            name: "WindowsillCore",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "WindowsillCoreTests",
            dependencies: ["WindowsillCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
