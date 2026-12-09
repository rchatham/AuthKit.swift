@testable import VaporServer
import XCTVapor
import Fluent

final class AccountLockoutTests: XCTestCase {
    var app: Application!

    override func setUp() async throws {
        try await super.setUp()
        app = try await TestHelpers.configureTestApp()
    }

    override func tearDown() async throws {
        try await TestHelpers.shutdownApp(app)
        try await super.tearDown()
    }

    // MARK: - Account Lockout Tests

    func testAccountLocksAfterMaxFailedAttempts() async throws {
        // Register a user
        _ = try await TestHelpers.registerTestUser(
            app: app,
            email: "locktest@example.com",
            password: "CorrectPassword123!"
        )
        try await TestHelpers.clearAccountLockoutRequestThrottle(app: app)

        // Attempt login with wrong password multiple times (default: 5 attempts)
        for attempt in 1...5 {
            try await app.test(.POST, "auth/login", beforeRequest: { req in
                try req.content.encode([
                    "username": "locktest@example.com",
                    "password": "WrongPassword"
                ])
            }, afterResponse: { res async throws in
                XCTAssertEqual(res.status, .unauthorized, "Attempt \(attempt) should fail")
            })
        }

        try await assertAccountState(email: "locktest@example.com", failedAttempts: 5, locked: true)
        try await TestHelpers.clearAccountLockoutRequestThrottle(app: app)

        // Next attempt should indicate account is locked
        try await app.test(.POST, "auth/login", beforeRequest: { req in
            try req.content.encode([
                "username": "locktest@example.com",
                "password": "WrongPassword"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .unauthorized)
            let body = try res.content.decode(LockoutErrorResponse.self)
            XCTAssertTrue(body.error)
            XCTAssertTrue(body.reason.contains("locked"), "Should mention account is locked")
        })
    }

    func testAccountLockPreventsLoginWithCorrectPassword() async throws {
        // Register a user
        _ = try await TestHelpers.registerTestUser(
            app: app,
            email: "lockcorrect@example.com",
            password: "CorrectPassword123!"
        )
        try await TestHelpers.clearAccountLockoutRequestThrottle(app: app)

        // Lock account with failed attempts
        for _ in 1...5 {
            try await app.test(.POST, "auth/login", beforeRequest: { req in
                try req.content.encode([
                    "username": "lockcorrect@example.com",
                    "password": "WrongPassword"
                ])
            }, afterResponse: { res async throws in
                XCTAssertEqual(res.status, .unauthorized)
            })
        }
        try await assertAccountState(email: "lockcorrect@example.com", failedAttempts: 5, locked: true)
        try await TestHelpers.clearAccountLockoutRequestThrottle(app: app)

        // Try logging in with CORRECT password while locked
        try await app.test(.POST, "auth/login", beforeRequest: { req in
            try req.content.encode([
                "username": "lockcorrect@example.com",
                "password": "CorrectPassword123!"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .unauthorized, "Should reject even correct password when locked")
            let body = try res.content.decode(LockoutErrorResponse.self)
            XCTAssertTrue(body.error)
            XCTAssertTrue(body.reason.contains("locked"))
        })
    }

    func testLockoutHeaderIncludesUnlockTime() async throws {
        // Register a user
        _ = try await TestHelpers.registerTestUser(
            app: app,
            email: "locktime@example.com",
            password: "CorrectPassword123!"
        )
        try await TestHelpers.clearAccountLockoutRequestThrottle(app: app)

        // Lock account
        for _ in 1...5 {
            try await app.test(.POST, "auth/login", beforeRequest: { req in
                try req.content.encode([
                    "username": "locktime@example.com",
                    "password": "WrongPassword"
                ])
            }, afterResponse: { res async throws in
                XCTAssertEqual(res.status, .unauthorized)
            })
        }
        try await assertAccountState(email: "locktime@example.com", failedAttempts: 5, locked: true)
        try await TestHelpers.clearAccountLockoutRequestThrottle(app: app)

        // Check for lock time header
        try await app.test(.POST, "auth/login", beforeRequest: { req in
            try req.content.encode([
                "username": "locktime@example.com",
                "password": "CorrectPassword123!"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .unauthorized)
            XCTAssertNotNil(res.headers.first(name: "X-Lock-Time"), "Should include lock expiration time")
        })
    }

    func testFailedAttemptsResetOnSuccessfulLogin() async throws {
        // Register a user
        _ = try await TestHelpers.registerTestUser(
            app: app,
            email: "resetattempts@example.com",
            password: "CorrectPassword123!"
        )
        try await TestHelpers.clearAccountLockoutRequestThrottle(app: app)

        // Make some failed attempts (but not enough to lock)
        for _ in 1...3 {
            try await app.test(.POST, "auth/login", beforeRequest: { req in
                try req.content.encode([
                    "username": "resetattempts@example.com",
                    "password": "WrongPassword"
                ])
            }, afterResponse: { res async throws in
                XCTAssertEqual(res.status, .unauthorized)
            })
        }
        try await assertAccountState(email: "resetattempts@example.com", failedAttempts: 3, locked: false)

        // Successfully log in
        try await app.test(.POST, "auth/login", beforeRequest: { req in
            try req.content.encode([
                "username": "resetattempts@example.com",
                "password": "CorrectPassword123!"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
        })

        try await assertAccountState(email: "resetattempts@example.com", failedAttempts: 0, locked: false)
        try await TestHelpers.clearAccountLockoutRequestThrottle(app: app)

        // Should be able to fail again without immediate lockout
        for _ in 1...3 {
            try await app.test(.POST, "auth/login", beforeRequest: { req in
                try req.content.encode([
                    "username": "resetattempts@example.com",
                    "password": "WrongPassword"
                ])
            }, afterResponse: { res async throws in
                XCTAssertEqual(res.status, .unauthorized)
                let body = try res.content.decode(LockoutErrorResponse.self)
                XCTAssertTrue(body.error)
                XCTAssertFalse(body.reason.contains("locked"), "Should not be locked yet after reset")
            })
        }
        try await assertAccountState(email: "resetattempts@example.com", failedAttempts: 3, locked: false)
    }

    func testAdminCanUnlockAccount() async throws {
        // Register and lock a user account
        let lockedUser = try await TestHelpers.registerTestUser(
            app: app,
            email: "adminunlock@example.com",
            password: "CorrectPassword123!"
        )
        try await TestHelpers.clearAccountLockoutRequestThrottle(app: app)

        // Lock the account
        for _ in 1...5 {
            try await app.test(.POST, "auth/login", beforeRequest: { req in
                try req.content.encode([
                    "username": "adminunlock@example.com",
                    "password": "WrongPassword"
                ])
            }, afterResponse: { res async throws in
                XCTAssertEqual(res.status, .unauthorized)
            })
        }
        try await assertAccountState(email: "adminunlock@example.com", failedAttempts: 5, locked: true)
        try await TestHelpers.clearAccountLockoutRequestThrottle(app: app)

        // Create admin user
        let admin = try await TestHelpers.createAdminUser(app: app)
        let adminToken = try await TestHelpers.loginUser(app: app, email: admin.email, password: "adminPassword123")

        // Admin unlocks the account
        try await app.test(.POST, "admin/users/\(lockedUser.user_id)/unlock", beforeRequest: { req in
            req.headers.bearerAuthorization = BearerAuthorization(token: adminToken.token)
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
        })

        try await assertAccountState(email: "adminunlock@example.com", failedAttempts: 0, locked: false)

        // User should now be able to log in
        try await app.test(.POST, "auth/login", beforeRequest: { req in
            try req.content.encode([
                "username": "adminunlock@example.com",
                "password": "CorrectPassword123!"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok, "Should be able to login after admin unlock")
        })
    }

    func testPasswordResetClearsFailedAttempts() async throws {
        // Register a user
        _ = try await TestHelpers.registerTestUser(
            app: app,
            email: "resetclears@example.com",
            password: "OldPassword123!"
        )
        try await TestHelpers.clearAccountLockoutRequestThrottle(app: app)

        // Make failed attempts
        for _ in 1...4 {
            try await app.test(.POST, "auth/login", beforeRequest: { req in
                try req.content.encode([
                    "username": "resetclears@example.com",
                    "password": "WrongPassword"
                ])
            }, afterResponse: { res async throws in
                XCTAssertEqual(res.status, .unauthorized)
            })
        }
        try await assertAccountState(email: "resetclears@example.com", failedAttempts: 4, locked: false)
        try await TestHelpers.clearAccountLockoutRequestThrottle(app: app)

        // Request password reset
        try await app.test(.POST, "auth/forgot-password", beforeRequest: { req in
            try req.content.encode(["email": "resetclears@example.com"])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
        })

        // Get reset token from database
        let storedUser = try await User.query(on: app.db)
            .filter(\.$email == "resetclears@example.com")
            .first()
        let user = try XCTUnwrap(storedUser, "Password-reset user must exist")
        let resetToken = try XCTUnwrap(user.passwordResetToken, "Forgot-password must persist a reset token")

        // Reset password
        try await app.test(.POST, "auth/reset-password", beforeRequest: { req in
            try req.content.encode([
                "token": resetToken,
                "password": "NewPassword123!"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
        })
        try await assertAccountState(email: "resetclears@example.com", failedAttempts: 0, locked: false)

        // Should be able to login with new password (failed attempts cleared)
        try await app.test(.POST, "auth/login", beforeRequest: { req in
            try req.content.encode([
                "username": "resetclears@example.com",
                "password": "NewPassword123!"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
        })
    }

    private func assertAccountState(email: String, failedAttempts: Int, locked: Bool) async throws {
        let storedUser = try await User.query(on: app.db)
            .filter(\.$email == email)
            .first()
        let user = try XCTUnwrap(storedUser, "Account-state user must exist: \(email)")
        XCTAssertEqual(user.failedLoginAttempts, failedAttempts)
        if locked {
            let lockedUntil = try XCTUnwrap(user.lockedUntil, "Five failures must persist a lock time")
            XCTAssertGreaterThan(lockedUntil, Date())
        } else {
            XCTAssertNil(user.lockedUntil, "Account must not retain a lock time")
        }
    }
}

private struct LockoutErrorResponse: Content {
    let error: Bool
    let reason: String
}
