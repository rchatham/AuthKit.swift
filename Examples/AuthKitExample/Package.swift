// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AuthKitExample",
    platforms: [
        .iOS(.v15),
        .macOS(.v12)
    ],
    products: [
        .library(
            name: "AuthKitExample",
            targets: ["AuthKitExample"]),
    ],
    dependencies: [
        .package(name: "AuthKit", path: "../..")
    ],
    targets: [
        .target(
            name: "AuthKitExample",
            dependencies: [
                "AuthKit",
                .product(name: "AuthKitUI", package: "AuthKit")
            ],
            path: "AuthKitExample",
            resources: [
                .process("Assets.xcassets"),
                .process("Preview Content"),
                .copy("AuthKitExample.entitlements")
            ])
    ]
)