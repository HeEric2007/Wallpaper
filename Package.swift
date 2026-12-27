// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Wallpaper",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "Wallpaper"),
    ]
)
