// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DeskNames",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "DeskNamesCore"),
        .executableTarget(name: "DeskNames", dependencies: ["DeskNamesCore"]),
        .testTarget(name: "DeskNamesCoreTests", dependencies: ["DeskNamesCore"]),
    ]
)
