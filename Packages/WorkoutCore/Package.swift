// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "WorkoutCore",
    platforms: [.iOS("27.0"), .watchOS("27.0"), .macOS("15.0")],
    products: [
        .library(name: "WorkoutCore", targets: ["WorkoutCore"])
    ],
    targets: [
        .target(name: "WorkoutCore"),
        .testTarget(
            name: "WorkoutCoreTests",
            dependencies: ["WorkoutCore"],
            resources: [.copy("Fixtures")]
        )
    ],
    swiftLanguageModes: [.v6]
)
