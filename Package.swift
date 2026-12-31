// swift-tools-version: 5.10
import PackageDescription

// Run the same pixel engine as the app against synthetic fixtures on macOS.
let package = Package(
    name: "PixelJoin",
    platforms: [.macOS(.v13), .iOS(.v17)],
    targets: [
        .target(name: "JoinCore", path: "App/Engine"),
        .testTarget(name: "JoinCoreTests", dependencies: ["JoinCore"], path: "Tests")
    ]
)
