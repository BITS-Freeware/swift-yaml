// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "swift-yaml",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
    ],
    products: [
        .library(name: "YAML", targets: ["YAML"]),
    ],
    targets: [
        .target(
            name: "YAML",
            path: "Sources/YAML"
        ),
        .testTarget(
            name: "YAMLTests",
            dependencies: ["YAML"],
            path: "Tests/YAMLTests",
            exclude: ["fixtures"]
        ),
        .testTarget(
            name: "ConformanceTests",
            dependencies: ["YAML"],
            path: "Tests/Conformance",
            exclude: ["yaml-test-suite", "expected-failures.txt"]
        ),
        .executableTarget(
            name: "SpecDump",
            dependencies: ["YAML"],
            path: "Tools/SpecDump"
        ),
        .executableTarget(
            name: "Probe",
            dependencies: ["YAML"],
            path: "Tools/Probe"
        ),
        .executableTarget(
            name: "Benchmark",
            dependencies: ["YAML"],
            path: "Tools/Benchmark"
        ),
    ]
)
