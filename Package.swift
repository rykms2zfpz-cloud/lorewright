// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Lorewright",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "Lorewright", path: "Sources/Lorewright")]
)
