// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OpenComputer",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "OpenComputer",
            path: "Sources/OpenComputer"
        )
    ]
)
