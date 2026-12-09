// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AuthServer",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        // Vapor server executable
        .executable(
            name: "vapor-server",
            targets: ["VaporServer"]
        ),
        // Test client executable
        .executable(
            name: "vapor-client",
            targets: ["VaporClient"]
        ),
    ],
    dependencies: [
        // The root package: the AuthKit client library and the framework-agnostic
        // AuthKitServer library, whose sources live in Sources/AuthKitServer here.
        .package(path: "../"),

        // Vapor framework
        .package(url: "https://github.com/vapor/vapor.git", from: "4.89.0"),

        // Database
        .package(url: "https://github.com/vapor/fluent.git", from: "4.8.0"),
        .package(url: "https://github.com/vapor/fluent-sqlite-driver.git", from: "4.3.0"),
        .package(url: "https://github.com/vapor/fluent-postgres-driver.git", from: "2.8.0"),

        // JWT
        .package(url: "https://github.com/vapor/jwt.git", from: "5.0.0"),

        // SMTP Email
        .package(url: "https://github.com/Kitura/Swift-SMTP.git", from: "6.0.0"),

        // Redis for rate limiting
        .package(url: "https://github.com/vapor/redis.git", from: "4.10.0"),
    ],
    targets: [
        // Vapor server implementation
        .executableTarget(
            name: "VaporServer",
            dependencies: [
                .product(name: "AuthKitServer", package: "AuthKit.swift"),
                .product(name: "Vapor", package: "vapor"),
                .product(name: "Fluent", package: "fluent"),
                .product(name: "FluentSQLiteDriver", package: "fluent-sqlite-driver"),
                .product(name: "FluentPostgresDriver", package: "fluent-postgres-driver"),
                .product(name: "JWT", package: "jwt"),
                .product(name: "SwiftSMTP", package: "Swift-SMTP"),
                .product(name: "Redis", package: "redis"),
            ],
            swiftSettings: [
                .unsafeFlags(["-parse-as-library"])
            ]
        ),

        // Test client
        .executableTarget(
            name: "VaporClient",
            dependencies: [
                .product(name: "AuthKit", package: "AuthKit.swift")
            ],
            swiftSettings: [
                .unsafeFlags(["-parse-as-library"])
            ]
        ),

        // Unit tests for AuthKitServer, which the root package declares
        .testTarget(
            name: "AuthKitServerTests",
            dependencies: [
                .product(name: "AuthKitServer", package: "AuthKit.swift")
            ],
            path: "Tests/AuthKitServerTests"
        ),

        // Integration tests for VaporServer
        .testTarget(
            name: "VaporServerTests",
            dependencies: [
                "VaporServer",
                .product(name: "XCTVapor", package: "vapor"),
            ],
            path: "Tests/VaporServerTests"
        ),
    ]
)
