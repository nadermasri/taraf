// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Taraf",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Taraf",
            path: "Sources/Taraf",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
