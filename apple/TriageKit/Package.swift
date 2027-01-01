// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "TriageKit",
    platforms: [.macOS(.v26), .iOS(.v26)],
    products: [
        .library(name: "TriageKit", targets: ["TriageKit"]),
        .library(name: "InventedClassApp", targets: ["InventedClassApp"]),
    ],
    dependencies: [
        .package(url: "https://github.com/rrgmc/classapp-lib", .upToNextMinor(from: "0.2.1")),
        .package(url: "https://github.com/RangelReale/personal-ai-shared", exact: "0.5.0"),
    ],
    targets: [
        .target(
            name: "TriageKit",
            dependencies: [
                .product(name: "ClassApp", package: "classapp-lib"),
                .product(name: "ClassAppTriage", package: "classapp-lib"),
                .product(name: "UpdateCheck", package: "personal-ai-shared"),
            ]),
        // An in-memory server with invented data, for the demo of the app and for the tests. The Android app
        // reads the same folder Resources/demo.
        .target(
            name: "InventedClassApp",
            dependencies: ["TriageKit", .product(name: "ClassAppTriage", package: "classapp-lib")],
            resources: [.copy("Resources/demo")]),
        .testTarget(name: "TriageKitTests", dependencies: ["TriageKit", "InventedClassApp"]),
    ],
    swiftLanguageModes: [.v6]
)
