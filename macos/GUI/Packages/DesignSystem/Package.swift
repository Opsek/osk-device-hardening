// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "DesignSystem",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "DesignSystem", targets: ["DesignSystem"])
    ],
    dependencies: [
        .package(path: "../Core"),
        .package(path: "../Domain"),
        .package(path: "../Localization")
    ],
    targets: [
        .target(name: "DesignSystem", dependencies: ["Core", "Domain", "Localization"]),
        .testTarget(name: "DesignSystemTests", dependencies: ["DesignSystem"])
    ]
)
