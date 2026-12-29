// swift-tools-version:5.5
import PackageDescription

let package = Package(
    name: "XMajan",
    platforms: [.macOS(.v11)],
    targets: [
        .executableTarget(
            name: "XMajan",
            path: "Sources/XMajan",
            resources: [.copy("Resources")]
        )
    ]
)
