// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SessionComposer",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(
            name: "SessionComposer",
            path: "Sources/SessionComposer",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
