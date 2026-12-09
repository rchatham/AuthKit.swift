@testable import VaporServer
import XCTVapor
import Fluent

final class RateLimitingTests: XCTestCase {
    var app: Application!

    override func setUp() async throws {
        try await super.setUp()
        app = try await TestHelpers.configureTestApp()
    }

    override func tearDown() async throws {
        try await TestHelpers.shutdownApp(app)
        try await super.tearDown()
    }

    // MARK: - Rate Limiting Tests

    func testRateLimitOnRegistration() async throws {
        // Rate limit is 5 attempts in 60 seconds for auth endpoints
        let maxAttempts = 5

        // Make requests up to the limit
        for attempt in 1...maxAttempts {
            try await app.test(.POST, "auth/register", beforeRequest: { req in
                try req.content.encode([
                    "email": "ratelimit\(attempt)@example.com",
                    "password": "password123",
                    "name": "Rate Test"
                ])
            }, afterResponse: { res async throws in
                // Should succeed (or fail for other reasons, but not rate limiting)
                XCTAssertNotEqual(res.status, .tooManyRequests, "Attempt \(attempt) should not be rate limited")
            })
        }

        // Next request should be rate limited
        try await app.test(.POST, "auth/register", beforeRequest: { req in
            try req.content.encode([
                "email": "ratelimit99@example.com",
                "password": "password123",
                "name": "Rate Test"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .tooManyRequests, "Should be rate limited after max attempts")
        })
    }

    func testRateLimitOnLogin() async throws {
        // Create the user without consuming the shared auth request bucket
        _ = try await TestHelpers.createUser(
            app: app,
            email: "loginratelimit@example.com",
            password: "CorrectPassword123!"
        )

        let maxAttempts = 5

        // Make failed login attempts up to the limit
        for attempt in 1...maxAttempts {
            try await app.test(.POST, "auth/login", beforeRequest: { req in
                try req.content.encode([
                    "username": "loginratelimit@example.com",
                    "password": "WrongPassword\(attempt)"
                ])
            }, afterResponse: { res async throws in
                XCTAssertEqual(res.status, .unauthorized, "Attempt \(attempt) should reach authentication")
            })
        }

        // Next attempt should be rate limited
        try await app.test(.POST, "auth/login", beforeRequest: { req in
            try req.content.encode([
                "username": "loginratelimit@example.com",
                "password": "WrongPassword"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .tooManyRequests, "Should be rate limited")
        })
    }

    func testRateLimitOnForgotPassword() async throws {
        let maxAttempts = 5

        // Make password reset requests up to the limit
        for attempt in 1...maxAttempts {
            try await app.test(.POST, "auth/forgot-password", beforeRequest: { req in
                try req.content.encode([
                    "email": "passwordreset\(attempt)@example.com"
                ])
            }, afterResponse: { res async throws in
                XCTAssertNotEqual(res.status, .tooManyRequests, "Attempt \(attempt) should not be rate limited")
            })
        }

        // Next request should be rate limited
        try await app.test(.POST, "auth/forgot-password", beforeRequest: { req in
            try req.content.encode([
                "email": "passwordreset99@example.com"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .tooManyRequests, "Should be rate limited")
        })
    }

    func testRateLimitResponseIncludesRetryAfterHeader() async throws {
        let maxAttempts = 5

        // Exhaust rate limit
        for _ in 1...maxAttempts {
            try await app.test(.POST, "auth/register", beforeRequest: { req in
                try req.content.encode([
                    "email": "retryafter\(UUID().uuidString)@example.com",
                    "password": "password123",
                    "name": "Test"
                ])
            })
        }

        // Check rate limited response has Retry-After header
        try await app.test(.POST, "auth/register", beforeRequest: { req in
            try req.content.encode([
                "email": "retryafter@example.com",
                "password": "password123",
                "name": "Test"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .tooManyRequests)
            XCTAssertNotNil(res.headers.first(name: "Retry-After"), "Should include Retry-After header")
        })
    }

    func testRateLimitIsSharedAcrossAuthEndpoints() async throws {
        // Exhaust rate limit on /auth/register
        for attempt in 1...5 {
            try await app.test(.POST, "auth/register", beforeRequest: { req in
                try req.content.encode([
                    "email": "endpoint\(attempt)@example.com",
                    "password": "password123",
                    "name": "Test"
                ])
            })
        }

        // /auth/register should be rate limited
        try await app.test(.POST, "auth/register", beforeRequest: { req in
            try req.content.encode([
                "email": "endpointfail@example.com",
                "password": "password123",
                "name": "Test"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .tooManyRequests)
        })

        // /auth/forgot-password shares the exhausted auth request bucket
        try await app.test(.POST, "auth/forgot-password", beforeRequest: { req in
            try req.content.encode([
                "email": "endpointworks@example.com"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .tooManyRequests, "Auth endpoints should share the same rate limit")
        })
    }

    func testRateLimitExcludesNonRateLimitedEndpoints() async throws {
        // Create and login a user
        let registerResponse = try await TestHelpers.registerTestUser(app: app, email: "noratetlimit@example.com")
        let token = registerResponse

        // /auth/refresh should not be rate limited (not in rateLimitedAuth group)
        for attempt in 1...10 {
            try await app.test(.POST, "auth/refresh", beforeRequest: { req in
                try req.content.encode([
                    "refreshToken": token.refresh_token!
                ])
            }, afterResponse: { res async throws in
                // Should work or fail for other reasons, but not rate limiting
                XCTAssertNotEqual(res.status, .tooManyRequests, "Refresh should not be rate limited (attempt \(attempt))")
            })
        }
    }

    func testSuccessfulRequestCountsTowardRateLimit() async throws {
        // Register users successfully (counts toward limit)
        for attempt in 1...5 {
            try await app.test(.POST, "auth/register", beforeRequest: { req in
                try req.content.encode([
                    "email": "success\(attempt)@example.com",
                    "password": "password123",
                    "name": "Test"
                ])
            }, afterResponse: { res async throws in
                XCTAssertEqual(res.status, .ok, "Attempt \(attempt) should succeed")
            })
        }

        // Next request should be rate limited even though previous were successful
        try await app.test(.POST, "auth/register", beforeRequest: { req in
            try req.content.encode([
                "email": "successfail@example.com",
                "password": "password123",
                "name": "Test"
            ])
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .tooManyRequests, "Should be rate limited after successful requests")
        })
    }

    func testRateLimitWindowReset() async throws {
        // This test would require waiting for the 60-second window
        // For CI/CD, we'll just document the behavior

        // TODO: In production, rate limits reset after 60 seconds
        // This could be tested with a shorter window in test config
        // or by mocking the time service
    }
}
