// swift-tools-version: 6.0
// Tests for ShirdiVani's data models (spec 7). The sources are the app's own files, linked in at
// Sources/ShirdiVaniCore, so the app and the tests compile the same code, as in AmritBani.
// Run: cd ios/ShirdiVaniTests && swift test   (the decode tests need data/app built first)
import PackageDescription

let package = Package(
    name: "ShirdiVaniTests",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "ShirdiVaniCore", path: "Sources/ShirdiVaniCore"),
        .testTarget(name: "ShirdiVaniCoreTests", dependencies: ["ShirdiVaniCore"], path: "Tests/ShirdiVaniCoreTests"),
    ]
)
