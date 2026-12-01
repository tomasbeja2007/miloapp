// swift-tools-version: 6.2
import PackageDescription

// MiloCore: pure, Foundation-only logic shared by the app and every extension.
// No SwiftUI / SwiftData / Apple-only frameworks, so it builds and tests on Linux too.
let package = Package(
    name: "MiloCore",
    platforms: [.iOS(.v26), .macOS(.v15)],
    products: [
        .library(name: "MiloCore", targets: ["MiloCore"]),
    ],
    targets: [
        .target(name: "MiloCore"),
        .testTarget(name: "MiloCoreTests", dependencies: ["MiloCore"]),
    ]
)
