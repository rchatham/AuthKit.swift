@testable import VaporServer
import XCTVapor
import Fluent

/// Test helper functions for VaporServer integration tests
struct TestHelpers {
    /// A secret that satisfies JWTSecretPolicy and is used nowhere but these tests.
    static let testJWTSecret = "vapor-server-tests-only-signing-secret-0123456789abcdef"

    /// Create and configure a test application with in-memory SQLite database
    static func configureTestApp() async throws -> Application {
        let app = try await Application.make(.testing)

        // Use in-memory SQLite for tests
        app.databases.use(.sqlite(.memory), as: .sqlite)

        // Configure JWT. The testing environment is not development, so the
        // policy requires a real secret; this one exists only for the tests.
        try await app.configureJWT(rawSecret: testJWTSecret)

        // Configure email service (mock)
        try app.configureEmailService()

        // Add migrations
        app.migrations.add(CreateUsers())
        app.migrations.add(CreateRateLimits())
        app.migrations.add(CreateRefreshTokens())

        // Run migrations
        try await app.autoMigrate()

        // Configure routes
        try routes(app)

        return app
    }

    /// Isolate account-lockout scenarios from the shared request throttle, not account state.
    static func clearAccountLockoutRequestThrottle(app: Application) async throws {
        XCTAssertNil(app.redisRateLimiter, "Lockout fixtures require the SQLite request limiter")
        guard app.redisRateLimiter == nil else {
            throw Abort(.internalServerError, reason: "Cannot isolate lockout fixtures with Redis enabled")
        }
        try await RateLimit.query(on: app.db)
            .filter(\.$identifier == "ip:unknown")
            .filter(\.$endpoint == "auth")
            .delete()
    }

    /// Shutdown and cleanup test application
    static func shutdownApp(_ app: Application) async throws {
        try await app.autoRevert()
        try await app.asyncShutdown()
    }

    /// Register a test user and return the login response
    static func registerTestUser(
        app: Application,
        email: String = "test@example.com",
        password: String = "testPassword123",
        name: String = "Test User"
    ) async throws -> LoginResponse {
        var response: LoginResponse?

        try await app.test(.POST, "auth/register", beforeRequest: { req in
            try req.content.encode(RegisterRequest(
                email: email,
                password: password,
                name: name
            ))
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
            response = try res.content.decode(LoginResponse.self)
        })

        return response!
    }

    /// Login a user and return the login response
    static func loginUser(
        app: Application,
        email: String,
        password: String
    ) async throws -> LoginResponse {
        var response: LoginResponse?

        try await app.test(.POST, "auth/login", beforeRequest: { req in
            try req.content.encode(LoginRequest(
                username: email,
                password: password
            ))
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
            response = try res.content.decode(LoginResponse.self)
        })

        return response!
    }

    /// Create an admin user directly in the database
    static func createAdminUser(
        app: Application,
        email: String = "admin@example.com",
        password: String = "adminPassword123"
    ) async throws -> User {
        let passwordHash = try Bcrypt.hash(password)
        let user = User(
            email: email.lowercased(),
            name: "Admin User",
            passwordHash: passwordHash,
            isAdmin: true,
            isEmailVerified: true
        )
        try await user.save(on: app.db)
        return user
    }

    /// Create a regular user directly in the database
    static func createUser(
        app: Application,
        email: String = "user@example.com",
        password: String = "userPassword123",
        isEmailVerified: Bool = true
    ) async throws -> User {
        let passwordHash = try Bcrypt.hash(password)
        let user = User(
            email: email.lowercased(),
            name: "Regular User",
            passwordHash: passwordHash,
            isAdmin: false,
            isEmailVerified: isEmailVerified
        )
        try await user.save(on: app.db)
        return user
    }
}

/// Extension to make testing with authorization easier
extension XCTHTTPRequest {
    mutating func setBearerAuth(_ token: String) {
        self.headers.bearerAuthorization = BearerAuthorization(token: token)
    }
}
