// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Taraf",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
    ],
    targets: [
        .executableTarget(
            name: "Taraf",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            path: "Sources/Taraf",
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        )
    ]
)
