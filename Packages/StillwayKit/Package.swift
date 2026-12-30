// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "StillwayKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "StillwayKit", targets: ["StillwayKit"])],
    targets: [
        .target(name: "StillwayKit"),
        .testTarget(name: "StillwayKitTests", dependencies: ["StillwayKit"]),
    ]
)
