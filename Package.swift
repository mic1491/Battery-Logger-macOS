// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BatteryLogger",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "BatteryCore",
            targets: ["BatteryCore"]
        )
    ],
    targets: [
        .target(
            name: "BatteryCore",
            path: "Sources/Core"
        ),
        .testTarget(
            name: "BatteryCoreTests",
            dependencies: ["BatteryCore"],
            path: "Tests/BatteryCoreTests"
        )
    ]
)
