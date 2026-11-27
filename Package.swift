// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Ditdah",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Ditdah", targets: ["Ditdah"]),
        .library(name: "DitdahCore", targets: ["DitdahCore"]),
    ],
    targets: [
        .target(
            name: "DitdahCore",
            linkerSettings: [.linkedFramework("IOKit")]
        ),
        .executableTarget(
            name: "Ditdah",
            dependencies: ["DitdahCore"]
        ),
        .testTarget(
            name: "DitdahCoreTests",
            dependencies: ["DitdahCore"]
        ),
    ]
)
