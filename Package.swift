// swift-tools-version:5.9
import PackageDescription

// The package makes the shared parser and process client testable without Xcode.
// The same sources are also compiled into the app and WidgetKit targets.
let package = Package(
    name: "GrokUsageCore",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "GrokUsageCore", targets: ["GrokUsageCore"]),
        .executable(name: "DataLayerCheck", targets: ["DataLayerCheck"]),
    ],
    targets: [
        .target(name: "GrokUsageCore", path: "Shared"),
        .executableTarget(
            name: "DataLayerCheck",
            dependencies: ["GrokUsageCore"],
            path: "Tools/DataLayerCheck"
        ),
    ]
)
