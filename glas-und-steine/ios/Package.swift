// swift-tools-version: 5.9

// Nur für automatische Tests der App-Logik (läuft auch auf Linux/Windows, ohne Mac).
// Die eigentliche App ist „GlasUndSteine.swiftpm“ (Swift Playgrounds / Xcode).

import PackageDescription

let package = Package(
    name: "GlasCore",
    platforms: [.iOS("18.0"), .macOS("14.0")],
    products: [
        .library(name: "GlasCore", targets: ["GlasCore"])
    ],
    targets: [
        .target(name: "GlasCore", path: "GlasUndSteine.swiftpm/Core"),
        .testTarget(name: "GlasCoreTests", dependencies: ["GlasCore"], path: "Tests/GlasCoreTests"),
    ]
)
