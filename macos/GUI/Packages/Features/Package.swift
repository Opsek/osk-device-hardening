// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Features",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "SettingsFeature", targets: ["SettingsFeature"]),
        .library(name: "DashboardFeature", targets: ["DashboardFeature"]),
        .library(name: "ModulesFeature", targets: ["ModulesFeature"]),
        .library(name: "SnapshotsFeature", targets: ["SnapshotsFeature"]),
        .library(name: "OnboardingFeature", targets: ["OnboardingFeature"]),
        .library(name: "MDMFeature", targets: ["MDMFeature"])
    ],
    dependencies: [
        .package(path: "../Core"),
        .package(path: "../Domain"),
        .package(path: "../DesignSystem"),
        .package(path: "../Localization")
    ],
    targets: [
        .target(
            name: "SettingsFeature",
            dependencies: ["Core", "Domain", "DesignSystem", "Localization"]
        ),
        .target(
            name: "DashboardFeature",
            dependencies: ["Core", "Domain", "DesignSystem", "Localization"]
        ),
        .target(
            name: "ModulesFeature",
            dependencies: ["Core", "Domain", "DesignSystem", "Localization"]
        ),
        .target(
            name: "SnapshotsFeature",
            dependencies: ["Core", "Domain", "DesignSystem", "Localization"]
        ),
        .target(
            name: "OnboardingFeature",
            dependencies: ["Core", "Domain", "DesignSystem", "Localization"]
        ),
        .target(
            name: "MDMFeature",
            dependencies: ["Core", "Domain", "DesignSystem", "Localization"]
        ),
        .testTarget(
            name: "SettingsFeatureTests",
            dependencies: [
                "SettingsFeature",
                .product(name: "DomainTesting", package: "Domain")
            ]
        ),
        .testTarget(
            name: "DashboardFeatureTests",
            dependencies: [
                "DashboardFeature",
                "Domain",
                .product(name: "DomainTesting", package: "Domain")
            ]
        ),
        .testTarget(
            name: "OnboardingFeatureTests",
            dependencies: [
                "OnboardingFeature",
                "Domain",
                .product(name: "DomainTesting", package: "Domain")
            ]
        )
    ]
)
