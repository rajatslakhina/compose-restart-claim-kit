// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "ComposeRestartClaimKit",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
        .tvOS(.v16),
        .watchOS(.v9)
    ],
    products: [
        .library(name: "ComposeRestartClaimKit", targets: ["ComposeRestartClaimKit"]),
        .executable(name: "ComposeRestartClaimDemo", targets: ["ComposeRestartClaimDemo"])
    ],
    targets: [
        .target(name: "ComposeRestartClaimKit"),
        .executableTarget(name: "ComposeRestartClaimDemo", dependencies: ["ComposeRestartClaimKit"]),
        .testTarget(name: "ComposeRestartClaimKitTests", dependencies: ["ComposeRestartClaimKit"],
                    resources: [.copy("Blind"), .copy("Oracle")])
    ],
    swiftLanguageModes: [.v6]
)
