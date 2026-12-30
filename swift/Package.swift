// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "VelvoCoeur",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "VelvoCoeur", targets: ["VelvoCoeur"])],
    targets: [
        // Comme pour l’appli, voir `project.yml`.
        .target(name: "VelvoCoeur", swiftSettings: [.unsafeFlags(["-Xfrontend", "-disable-dynamic-actor-isolation"])]),
        .testTarget(name: "VelvoCoeurTests", dependencies: ["VelvoCoeur"], resources: [.copy("References")]),
    ]
)
