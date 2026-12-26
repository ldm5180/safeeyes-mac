// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SafeEyesCore",
    platforms: [.macOS(.v14)],
    products: [.library(name: "SafeEyesCore", targets: ["SafeEyesCore"])],
    targets: [
        .target(name: "SafeEyesCore"),
        .testTarget(name: "SafeEyesCoreTests", dependencies: ["SafeEyesCore"], resources: [.copy("Fixtures")]),
    ]
)
