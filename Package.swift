// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "OpenMenuBarKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "OpenMenuBarKit", targets: ["OpenMenuBarKit"]),
    ],
    targets: [
        .target(name: "OpenMenuBarKit", resources: [.process("Resources")]),
        .testTarget(name: "OpenMenuBarKitTests", dependencies: ["OpenMenuBarKit"]),
    ]
)
