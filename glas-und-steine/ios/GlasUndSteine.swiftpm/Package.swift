// swift-tools-version: 5.9

// App-Paket für Swift Playgrounds (iPad / Mac) und Xcode.
// Öffnen: Ordner „GlasUndSteine.swiftpm“ in Swift Playgrounds auf dem iPad.

import PackageDescription
import AppleProductTypes

let package = Package(
    name: "Glas & Steine",
    platforms: [
        .iOS("18.0")
    ],
    products: [
        .iOSApplication(
            name: "Glas & Steine",
            targets: ["AppModule"],
            bundleIdentifier: "app.glasundsteine.ios",
            teamIdentifier: "",
            displayVersion: "0.1",
            bundleVersion: "1",
            appIcon: .placeholder(icon: .leaf),
            accentColor: .presetColor(.teal),
            supportedDeviceFamilies: [
                .pad,
                .phone
            ],
            supportedInterfaceOrientations: [
                .portrait,
                .landscapeRight,
                .landscapeLeft,
                .portraitUpsideDown(.when(deviceFamilies: [.pad]))
            ]
        )
    ],
    targets: [
        .executableTarget(
            name: "AppModule",
            path: "."
        )
    ]
)
