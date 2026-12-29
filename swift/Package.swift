// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "VelvoCoeur",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "VelvoCoeur", targets: ["VelvoCoeur"])],
    targets: [
        .target(name: "VelvoCoeur"),
        .testTarget(name: "VelvoCoeurTests", dependencies: ["VelvoCoeur"], resources: [.copy("References")]),
    ]
)
