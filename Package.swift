// swift-tools-version: 6.2
import PackageDescription

let settings: [SwiftSetting] = [.defaultIsolation(MainActor.self)]

let package = Package(
    name: "Boxes",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "BoxesKit", swiftSettings: settings),
        .executableTarget(name: "Boxes", dependencies: ["BoxesKit"], swiftSettings: settings),
        // Plain checks rather than Swift Testing, so they run on any toolchain: `swift run BoxesChecks`.
        .executableTarget(name: "BoxesChecks", dependencies: ["BoxesKit"], swiftSettings: settings),
    ]
)
