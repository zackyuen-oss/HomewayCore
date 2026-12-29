// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "HomewayCore",
    platforms: [.iOS(.v17), .watchOS(.v10), .macOS(.v13)],
    products: [
        .library(name: "HomewayCore", targets: ["HomewayCore"])
    ],
    targets: [
        .target(name: "HomewayCore"),
        .testTarget(name: "HomewayCoreTests", dependencies: ["HomewayCore"])
    ]
)
