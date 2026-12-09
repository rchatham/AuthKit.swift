@testable import VaporServer
import XCTVapor
import Fluent

final class AdminControllerTests: XCTestCase {
    var app: Application!
    var adminToken: String!
    var admin: User!

    override func setUp() async throws {
        try await super.setUp()
        app = try await TestHelpers.configureTestApp()

        // Create admin user and get token
        admin = try await TestHelpers.createAdminUser(app: app, email: "admin@test.com", password: "adminPass123")
        let loginResponse = try await TestHelpers.loginUser(app: app, email: "admin@test.com", password: "adminPass123")
        adminToken = loginResponse.token
    }

    override func tearDown() async throws {
        try await TestHelpers.shutdownApp(app)
        try await super.tearDown()
    }

    // MARK: - List Users Tests

    func testListUsersAsAdmin() async throws {
        // Create some users
        _ = try await TestHelpers.createUser(app: app, email: "user1@test.com")
        _ = try await TestHelpers.createUser(app: app, email: "user2@test.com")

        // Response is a Page<User.Public>, which is a paginated response
        struct PageResponse: Content {
            let items: [User.Public]
            let metadata: PageMetadata

            struct PageMetadata: Content {
                let page: Int
                let per: Int
                let total: Int
            }
        }

        try await app.test(.GET, "admin/users", beforeRequest: { req in
            req.headers.bearerAuthorization = BearerAuthorization(token: adminToken)
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)

            let page = try res.content.decode(PageResponse.self)
            XCTAssertGreaterThanOrEqual(page.items.count, 3) // admin + 2 users
        })
    }

    func testListUsersAsNonAdmin() async throws {
        // Create regular user and login
        _ = try await TestHelpers.createUser(app: app, email: "regular@test.com", password: "password123")
        let loginResponse = try await TestHelpers.loginUser(app: app, email: "regular@test.com", password: "password123")

        try await app.test(.GET, "admin/users", beforeRequest: { req in
            req.headers.bearerAuthorization = BearerAuthorization(token: loginResponse.token)
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .forbidden)
        })
    }

    func testListUsersUnauthenticated() async throws {
        try await app.test(.GET, "admin/users", afterResponse: { res async throws in
            XCTAssertEqual(res.status, .unauthorized)
        })
    }

    // MARK: - Get User Details Tests

    func testGetUserDetails() async throws {
        let user = try await TestHelpers.createUser(app: app, email: "details@test.com")

        try await app.test(.GET, "admin/users/\(user.id!)", beforeRequest: { req in
            req.headers.bearerAuthorization = BearerAuthorization(token: adminToken)
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)

            let userDetails = try res.content.decode(User.Public.self)
            XCTAssertEqual(userDetails.email, "details@test.com")
        })
    }

    func testGetUserDetailsNotFound() async throws {
        let fakeId = UUID()

        try await app.test(.GET, "admin/users/\(fakeId)", beforeRequest: { req in
            req.headers.bearerAuthorization = BearerAuthorization(token: adminToken)
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .notFound)
        })
    }

    // MARK: - Update User Tests

    func testUpdateUser() async throws {
        let user = try await TestHelpers.createUser(app: app, email: "update@test.com")

        struct UpdateRequest: Content {
            let name: String
            let isAdmin: Bool
        }

        try await app.test(.PATCH, "admin/users/\(user.id!)", beforeRequest: { req in
            req.headers.bearerAuthorization = BearerAuthorization(token: adminToken)
            try req.content.encode(UpdateRequest(name: "Updated Name", isAdmin: true))
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)

            let updated = try res.content.decode(User.Public.self)
            XCTAssertEqual(updated.name, "Updated Name")
            XCTAssertTrue(updated.isAdmin)
        })
    }

    // MARK: - Delete User Tests

    func testDeleteUser() async throws {
        let user = try await TestHelpers.createUser(app: app, email: "delete@test.com")
        let userId = user.id!

        try await app.test(.DELETE, "admin/users/\(userId)", beforeRequest: { req in
            req.headers.bearerAuthorization = BearerAuthorization(token: adminToken)
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
        })

        // Verify user is deleted
        let deletedUser = try await User.find(userId, on: app.db)
        XCTAssertNil(deletedUser)
    }

    func testDeleteNonexistentUser() async throws {
        let fakeId = UUID()

        try await app.test(.DELETE, "admin/users/\(fakeId)", beforeRequest: { req in
            req.headers.bearerAuthorization = BearerAuthorization(token: adminToken)
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .notFound)
        })
    }

    // MARK: - Unlock Account Tests

    func testUnlockAccount() async throws {
        // Create a locked user
        let user = try await TestHelpers.createUser(app: app, email: "locked@test.com")
        user.failedLoginAttempts = 5
        user.lockedUntil = Date().addingTimeInterval(3600) // locked for 1 hour
        try await user.save(on: app.db)

        try await app.test(.POST, "admin/users/\(user.id!)/unlock", beforeRequest: { req in
            req.headers.bearerAuthorization = BearerAuthorization(token: adminToken)
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
        })

        // Verify user is unlocked
        let unlockedUser = try await User.find(user.id, on: app.db)!
        XCTAssertEqual(unlockedUser.failedLoginAttempts, 0)
        XCTAssertNil(unlockedUser.lockedUntil)
    }

    // MARK: - Verify Email Tests

    func testManuallyVerifyEmail() async throws {
        let user = try await TestHelpers.createUser(app: app, email: "unverified@test.com", isEmailVerified: false)

        try await app.test(.POST, "admin/users/\(user.id!)/verify-email", beforeRequest: { req in
            req.headers.bearerAuthorization = BearerAuthorization(token: adminToken)
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
        })

        // Verify email is verified
        let verifiedUser = try await User.find(user.id, on: app.db)!
        XCTAssertTrue(verifiedUser.isEmailVerified)
    }

    // MARK: - Stats Tests

    func testGetStats() async throws {
        // Create some users
        _ = try await TestHelpers.createUser(app: app, email: "stats1@test.com")
        _ = try await TestHelpers.createUser(app: app, email: "stats2@test.com")

        try await app.test(.GET, "admin/stats", beforeRequest: { req in
            req.headers.bearerAuthorization = BearerAuthorization(token: adminToken)
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)

            // SystemStats uses camelCase
            struct StatsResponse: Content {
                let totalUsers: Int
                let verifiedUsers: Int
                let adminUsers: Int
                let lockedUsers: Int
                let activeRefreshTokens: Int
            }

            let stats = try res.content.decode(StatsResponse.self)
            XCTAssertGreaterThanOrEqual(stats.totalUsers, 3) // admin + 2 users
        })
    }

    // MARK: - Non-Admin Access Tests

    func testNonAdminCannotAccessAdminEndpoints() async throws {
        // Create regular user and login
        _ = try await TestHelpers.createUser(app: app, email: "nonadmin@test.com", password: "password123")
        let loginResponse = try await TestHelpers.loginUser(app: app, email: "nonadmin@test.com", password: "password123")
        let regularToken = loginResponse.token

        // Test all admin endpoints
        let endpoints: [(HTTPMethod, String)] = [
            (.GET, "admin/users"),
            (.GET, "admin/users/\(admin.id!)"),
            (.PATCH, "admin/users/\(admin.id!)"),
            (.DELETE, "admin/users/\(admin.id!)"),
            (.POST, "admin/users/\(admin.id!)/unlock"),
            (.POST, "admin/users/\(admin.id!)/verify-email"),
            (.GET, "admin/stats"),
        ]

        for (method, path) in endpoints {
            try await app.test(method, path, beforeRequest: { req in
                req.headers.bearerAuthorization = BearerAuthorization(token: regularToken)
            }, afterResponse: { res async throws in
                XCTAssertEqual(res.status, .forbidden, "Non-admin should not access \(method) \(path)")
            })
        }
    }
}
