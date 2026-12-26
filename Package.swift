// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "FocusDeck",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "FocusDeckShared", targets: ["FocusDeckShared"]),
        .executable(name: "FocusDeck", targets: ["FocusDeck"]),
    ],
    targets: [
        .target(name: "FocusDeckShared", path: "Sources/FocusDeckShared"),
        .executableTarget(
            name: "FocusDeck",
            dependencies: ["FocusDeckShared"],
            path: "Sources/FocusDeck"
        ),
    ]
)
