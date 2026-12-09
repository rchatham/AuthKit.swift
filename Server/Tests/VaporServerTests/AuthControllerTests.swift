@testable import VaporServer
import XCTVapor
import Fluent

final class AuthControllerTests: XCTestCase {
    var app: Application!

    override func setUp() async throws {
        try await super.setUp()
        app = try await TestHelpers.configureTestApp()
    }

    override func tearDown() async throws {
        try await TestHelpers.shutdownApp(app)
        try await super.tearDown()
    }

    // MARK: - Registration Tests

    func testRegisterNewUser() async throws {
        try await app.test(.POST, "auth/register", beforeRequest: { req in
            try req.content.encode([
                "email": "newuser@example.com",
                "password": "password123",
                "name": "New User"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)

            let response = try res.content.decode(LoginResponse.self)
            XCTAssertNotNil(response.token)
            XCTAssertNotNil(response.user_id)
            XCTAssertNotNil(response.refresh_token)
        })
    }

    func testRegisterDuplicateEmail() async throws {
        // First registration
        _ = try await TestHelpers.registerTestUser(app: app, email: "duplicate@example.com")

        // Second registration with same email
        try await app.test(.POST, "auth/register", beforeRequest: { req in
            try req.content.encode([
                "email": "duplicate@example.com",
                "password": "password123",
                "name": "Another User"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .conflict)
        })
    }

    func testRegisterInvalidEmail() async throws {
        try await app.test(.POST, "auth/register", beforeRequest: { req in
            try req.content.encode([
                "email": "not-an-email",
                "password": "password123",
                "name": "Test User"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .badRequest)
        })
    }

    func testRegisterWeakPassword() async throws {
        try await app.test(.POST, "auth/register", beforeRequest: { req in
            try req.content.encode([
                "email": "test@example.com",
                "password": "short",
                "name": "Test User"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .badRequest)
        })
    }

    // MARK: - Login Tests

    func testLoginSuccess() async throws {
        // Create user
        _ = try await TestHelpers.createUser(app: app, email: "login@example.com", password: "password123")

        try await app.test(.POST, "auth/login", beforeRequest: { req in
            try req.content.encode([
                "username": "login@example.com",
                "password": "password123"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)

            let response = try res.content.decode(LoginResponse.self)
            XCTAssertNotNil(response.token)
            XCTAssertNotNil(response.refresh_token)
        })
    }

    func testLoginInvalidPassword() async throws {
        // Create user
        _ = try await TestHelpers.createUser(app: app, email: "wrongpw@example.com", password: "correctPassword")

        try await app.test(.POST, "auth/login", beforeRequest: { req in
            try req.content.encode([
                "username": "wrongpw@example.com",
                "password": "wrongPassword"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .unauthorized)
        })
    }

    func testLoginNonexistentUser() async throws {
        try await app.test(.POST, "auth/login", beforeRequest: { req in
            try req.content.encode([
                "username": "nonexistent@example.com",
                "password": "password123"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .unauthorized)
        })
    }

    func testLoginLegacyEndpoint() async throws {
        // Create user
        _ = try await TestHelpers.createUser(app: app, email: "legacy@example.com", password: "password123")

        // Test legacy /login endpoint
        try await app.test(.POST, "login", beforeRequest: { req in
            try req.content.encode([
                "username": "legacy@example.com",
                "password": "password123"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
        })
    }

    // MARK: - Token Refresh Tests

    func testTokenRefresh() async throws {
        // Register and get tokens
        let loginResponse = try await TestHelpers.registerTestUser(app: app, email: "refresh@example.com")

        try await app.test(.POST, "auth/refresh", beforeRequest: { req in
            try req.content.encode([
                "refreshToken": loginResponse.refresh_token!
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)

            let response = try res.content.decode(TokenResponse.self)
            XCTAssertNotNil(response.access_token)
        })
    }

    func testTokenRefreshInvalidToken() async throws {
        try await app.test(.POST, "auth/refresh", beforeRequest: { req in
            try req.content.encode([
                "refreshToken": "invalid-token-12345"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .unauthorized)
        })
    }

    // MARK: - Profile Tests

    func testGetProfileAuthenticated() async throws {
        // Register and get token
        let loginResponse = try await TestHelpers.registerTestUser(app: app, email: "profile@example.com")

        try await app.test(.GET, "profile", beforeRequest: { req in
            req.headers.bearerAuthorization = BearerAuthorization(token: loginResponse.token)
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)

            let profile = try res.content.decode(User.Public.self)
            XCTAssertEqual(profile.email, "profile@example.com")
        })
    }

    func testGetProfileUnauthenticated() async throws {
        try await app.test(.GET, "profile", afterResponse: { res async throws in
            XCTAssertEqual(res.status, .unauthorized)
        })
    }

    func testGetProfileInvalidToken() async throws {
        try await app.test(.GET, "profile", beforeRequest: { req in
            req.headers.bearerAuthorization = BearerAuthorization(token: "invalid-jwt-token")
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .unauthorized)
        })
    }

    // MARK: - Logout Tests

    func testLogout() async throws {
        // Register and get tokens
        let loginResponse = try await TestHelpers.registerTestUser(app: app, email: "logout@example.com")

        try await app.test(.POST, "logout", beforeRequest: { req in
            req.headers.bearerAuthorization = BearerAuthorization(token: loginResponse.token)
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)

            let message = try res.content.decode(MessageResponse.self)
            XCTAssertEqual(message.message, "Logged out successfully")
        })

        // Verify refresh token no longer works
        try await app.test(.POST, "auth/refresh", beforeRequest: { req in
            try req.content.encode([
                "refreshToken": loginResponse.refresh_token!
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .unauthorized)
        })
    }

    // MARK: - Email Verification Tests

    func testEmailVerification() async throws {
        // Create user with verification token
        let user = try await TestHelpers.createUser(app: app, email: "verify@example.com", isEmailVerified: false)
        user.generateEmailVerificationToken()
        try await user.save(on: app.db)

        let token = user.emailVerificationToken!

        try await app.test(.GET, "auth/verify-email/\(token)", afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)

            let message = try res.content.decode(MessageResponse.self)
            XCTAssertEqual(message.message, "Email verified successfully")
        })

        // Verify user is now verified
        let updatedUser = try await User.find(user.id, on: app.db)!
        XCTAssertTrue(updatedUser.isEmailVerified)
    }

    func testEmailVerificationInvalidToken() async throws {
        try await app.test(.GET, "auth/verify-email/invalid-token", afterResponse: { res async throws in
            XCTAssertEqual(res.status, .notFound)
        })
    }

    // MARK: - Password Reset Tests

    func testForgotPassword() async throws {
        // Create user
        _ = try await TestHelpers.createUser(app: app, email: "forgot@example.com")

        try await app.test(.POST, "auth/forgot-password", beforeRequest: { req in
            try req.content.encode([
                "email": "forgot@example.com"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
        })
    }

    func testForgotPasswordNonexistentEmail() async throws {
        // Should still return 200 to not reveal email existence
        try await app.test(.POST, "auth/forgot-password", beforeRequest: { req in
            try req.content.encode([
                "email": "nonexistent@example.com"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
        })
    }

    func testResetPassword() async throws {
        // Create user with reset token
        let user = try await TestHelpers.createUser(app: app, email: "reset@example.com", password: "oldPassword123")
        user.generatePasswordResetToken()
        try await user.save(on: app.db)

        let token = user.passwordResetToken!

        try await app.test(.POST, "auth/reset-password", beforeRequest: { req in
            try req.content.encode([
                "token": token,
                "password": "newPassword456"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
        })

        // Verify can login with new password
        try await app.test(.POST, "auth/login", beforeRequest: { req in
            try req.content.encode([
                "username": "reset@example.com",
                "password": "newPassword456"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
        })
    }

    // MARK: - Change Password Tests

    func testChangePassword() async throws {
        // Create user and login
        _ = try await TestHelpers.createUser(app: app, email: "change@example.com", password: "oldPassword123")
        let loginResponse = try await TestHelpers.loginUser(app: app, email: "change@example.com", password: "oldPassword123")

        try await app.test(.POST, "change-password", beforeRequest: { req in
            req.headers.bearerAuthorization = BearerAuthorization(token: loginResponse.token)
            try req.content.encode([
                "currentPassword": "oldPassword123",
                "newPassword": "newPassword456"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
        })

        // Verify can login with new password
        try await app.test(.POST, "auth/login", beforeRequest: { req in
            try req.content.encode([
                "username": "change@example.com",
                "password": "newPassword456"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
        })
    }

    func testChangePasswordWrongCurrent() async throws {
        // Create user and login
        _ = try await TestHelpers.createUser(app: app, email: "wrongcurrent@example.com", password: "correctPassword")
        let loginResponse = try await TestHelpers.loginUser(app: app, email: "wrongcurrent@example.com", password: "correctPassword")

        try await app.test(.POST, "change-password", beforeRequest: { req in
            req.headers.bearerAuthorization = BearerAuthorization(token: loginResponse.token)
            try req.content.encode([
                "currentPassword": "wrongPassword",
                "newPassword": "newPassword456"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .unauthorized)
        })
    }

    // MARK: - Token Validation Tests

    func testTokenValidation() async throws {
        let loginResponse = try await TestHelpers.registerTestUser(app: app, email: "validate@example.com")

        try await app.test(.GET, "verify", beforeRequest: { req in
            req.headers.bearerAuthorization = BearerAuthorization(token: loginResponse.token)
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)

            let validation = try res.content.decode(ValidationResponse.self)
            XCTAssertTrue(validation.valid)
            XCTAssertNotNil(validation.user_id)
        })
    }

    func testTokenValidationInvalid() async throws {
        try await app.test(.GET, "verify", beforeRequest: { req in
            req.headers.bearerAuthorization = BearerAuthorization(token: "invalid-token")
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)

            let validation = try res.content.decode(ValidationResponse.self)
            XCTAssertFalse(validation.valid)
            XCTAssertNil(validation.user_id)
        })
    }

    // MARK: - Health Check Tests

    func testHealthCheck() async throws {
        try await app.test(.GET, "health", afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)

            let health = try res.content.decode(EnhancedHealthResponse.self)
            XCTAssertEqual(health.status, "degraded")
            XCTAssertEqual(health.services.database.status, .up)
            XCTAssertEqual(health.services.redis.status, .notConfigured)
        })
    }
}
