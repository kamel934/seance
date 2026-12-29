// swift-tools-version: 6.0
import PackageDescription

// VLC 4 pour iPhone, tel que VideoLAN le publie. La somme de contrôle garantit le fichier.
let package = Package(
    name: "VLCKit",
    platforms: [.iOS(.v18)],
    products: [.library(name: "VLCKit", targets: ["VLCKit"])],
    targets: [
        .binaryTarget(
            name: "VLCKit",
            url: "https://download.videolan.org/cocoapods/prod/VLCKit-4.0-20261217-1231.zip",
            checksum: "e591ce378ebcb8ee3f8d1317b880cfd9aa40d52a5572a1cf322c8b90de681270"
        ),
    ]
)
