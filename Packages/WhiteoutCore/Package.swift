// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "WhiteoutCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "WhiteoutCore", targets: ["WhiteoutCore"])],
    targets: [
        .target(name: "WhiteoutCore"),
        .testTarget(name: "WhiteoutCoreTests", dependencies: ["WhiteoutCore"]),
    ]
)
