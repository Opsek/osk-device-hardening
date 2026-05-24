// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Domain",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "Domain", targets: ["Domain"]),
        .library(name: "DomainTesting", targets: ["DomainTesting"])
    ],
    dependencies: [
        .package(path: "../Core")
    ],
    targets: [
        .target(name: "Domain", dependencies: ["Core"]),
        .target(name: "DomainTesting", dependencies: ["Domain"]),
        .testTarget(name: "DomainTests", dependencies: ["Domain", "DomainTesting"])
    ]
)
