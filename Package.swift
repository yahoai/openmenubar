// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "OpenMenuBarKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "OpenMenuBarKit", targets: ["OpenMenuBarKit"]),
    ],
    targets: [
        .target(name: "OpenMenuBarKit"),
    ]
)
