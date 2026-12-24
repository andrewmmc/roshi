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
        .target(
            name: "RoshiKit",
            resources: [.process("Resources")],
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
        .testTarget(
            name: "RoshiKitTests",
            dependencies: ["RoshiKit"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
