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
        // An in-memory server with invented data. Every file is inside `#if DEBUG`, so the module is
        // empty in a release build.
        .target(name: "InventedClassApp", dependencies: ["TriageKit"]),
        .testTarget(name: "TriageKitTests", dependencies: ["TriageKit", "InventedClassApp"]),
    ],
    swiftLanguageModes: [.v6]
)
