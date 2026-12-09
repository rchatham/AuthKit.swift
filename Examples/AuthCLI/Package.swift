// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AuthCLI",
    platforms: [
        .macOS(.v10_15)
    ],
    products: [
        .executable(
            name: "authcli",
            targets: ["AuthCLI"]
        ),
    ],
    dependencies: [
        .package(path: "../../"),
    ],
    targets: [
        .executableTarget(
            name: "AuthCLI",
            dependencies: [
                .product(name: "AuthKit", package: "AuthKit.swift")
            ],
            swiftSettings: [
                .unsafeFlags(["-parse-as-library"])
            ]
        ),
    ]
)
