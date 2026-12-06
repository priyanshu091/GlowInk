// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GlowInk",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "GlowInk", targets: ["GlowInk"])],
    targets: [
        .executableTarget(name: "GlowInk"),
        .testTarget(name: "GlowInkTests", dependencies: ["GlowInk"])
    ]
)
