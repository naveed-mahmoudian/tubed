// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Tubed",
    platforms: [.macOS(.v15)],
    targets: [
        // Pure logic: models, yt-dlp argument building, output parsing. No UI, no side effects.
        .target(name: "TubedCore"),
        // The SwiftUI app.
        .executableTarget(name: "Tubed", dependencies: ["TubedCore"]),
        .testTarget(
            name: "TubedCoreTests",
            dependencies: ["TubedCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
