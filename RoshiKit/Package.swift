// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RoshiKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "RoshiKit", targets: ["RoshiKit"])
    ],
    targets: [
        .target(name: "RoshiKit"),
        .testTarget(name: "RoshiKitTests", dependencies: ["RoshiKit"]),
    ]
)
