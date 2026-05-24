// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Features",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "SharedFeatureUI", targets: ["SharedFeatureUI"]),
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
            name: "SharedFeatureUI",
            dependencies: ["Core", "Domain", "DesignSystem"]
        ),
        .target(
            name: "SettingsFeature",
            dependencies: ["Core", "Domain", "DesignSystem", "Localization"]
        ),
        .target(
            name: "DashboardFeature",
            dependencies: ["Core", "Domain", "DesignSystem", "Localization", "SharedFeatureUI"]
        ),
        .target(
            name: "ModulesFeature",
            dependencies: ["Core", "Domain", "DesignSystem", "Localization", "SharedFeatureUI"]
        ),
        .target(
            name: "SnapshotsFeature",
            dependencies: ["Core", "Domain", "DesignSystem", "Localization", "SharedFeatureUI"]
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
            name: "SharedFeatureUITests",
            dependencies: ["SharedFeatureUI"]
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
        ),
        .testTarget(
            name: "ModulesFeatureTests",
            dependencies: [
                "ModulesFeature",
                "Domain",
                .product(name: "DomainTesting", package: "Domain")
            ]
        ),
        .testTarget(
            name: "SnapshotsFeatureTests",
            dependencies: [
                "SnapshotsFeature",
                "Domain",
                .product(name: "DomainTesting", package: "Domain")
            ]
        ),
        .testTarget(
            name: "MDMFeatureTests",
            dependencies: [
                "MDMFeature",
                "Domain",
                .product(name: "DomainTesting", package: "Domain")
            ]
        )
    ]
)
