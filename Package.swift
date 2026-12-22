// swift-tools-version:5.9
import PackageDescription
let package = Package(
    name: "FocusDeck",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "FocusDeck", path: "Sources/FocusDeck")]
)
