// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GrainFoundry",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "GrainFoundryCore", targets: ["GrainFoundryCore"]),
        .executable(name: "grainfoundry", targets: ["grainfoundry"]),
    ],
    targets: [
        .target(name: "GrainFoundryCore"),
        .executableTarget(name: "grainfoundry", dependencies: ["GrainFoundryCore"]),
        .testTarget(name: "GrainFoundryCoreTests", dependencies: ["GrainFoundryCore"]),
    ]
)
