// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "Harbor",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "Harbor", targets: ["Harbor"]),
        .library(name: "DroidKit", targets: ["DroidKit"]),
    ],
    targets: [
        // adb process runner, output parsers and high-level device operations. No UI.
        .target(name: "DroidKit"),
        // The SwiftUI app.
        .executableTarget(name: "Harbor", dependencies: ["DroidKit"]),
        .testTarget(name: "DroidKitTests", dependencies: ["DroidKit"]),
    ],
    swiftLanguageModes: [.v5]
)
