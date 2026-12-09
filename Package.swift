// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AuthKit",
    platforms: [
        .iOS(.v13),
        .macOS(.v10_15),
        .tvOS(.v13),
        .watchOS(.v6)
    ],
    products: [
        .library(
            name: "AuthKit",
            targets: ["AuthKit"]
        ),
        .library(
            name: "AuthKitUI",
            targets: ["AuthKitUI"]
        ),
        .library(
            name: "AuthKitTesting",
            targets: ["AuthKitTesting"]
        ),
        // Framework-agnostic server-side auth utilities with no dependencies.
        // The sources live under Server/, are used by the Vapor server there,
        // and are tested by the Server package (`swift test --package-path Server`).
        .library(
            name: "AuthKitServer",
            targets: ["AuthKitServer"]
        ),
    ],
    dependencies: [],
    targets: [
        .target(
            name: "AuthKit",
            dependencies: []
        ),
        .target(
            name: "AuthKitUI",
            dependencies: ["AuthKit"]
        ),
        .target(
            name: "AuthKitTesting",
            dependencies: ["AuthKit"]
        ),
        .target(
            name: "AuthKitServer",
            dependencies: [],
            path: "Server/Sources/AuthKitServer"
        ),
        .testTarget(
            name: "AuthKitTests",
            dependencies: ["AuthKit", "AuthKitUI", "AuthKitTesting"]
        ),
    ]
)
