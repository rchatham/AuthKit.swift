import XCTest
@testable import AuthKit

final class AuthClientTests: XCTestCase {
    var mockNetworkClient: MockNetworkClient!
    var authClient: AuthClient!
    var config: AuthConfig!

    override func setUp() {
        super.setUp()
        mockNetworkClient = MockNetworkClient()
        // Use standard OAuth endpoints by default
        config = try! AuthConfig(
            baseURL: URL(string: "https://api.example.com")!,
            endpoints: .default
        )
        authClient = AuthClient(config: config, networkClient: mockNetworkClient)
    }

    override func tearDown() {
        mockNetworkClient = nil
        authClient = nil
        config = nil
        super.tearDown()
    }

    // MARK: - Standard OAuth Format Tests

    func testLoginWithStandardOAuthFormat() async throws {
        let credentials = AuthCredentials(username: "testuser", password: "testpass")

        mockNetworkClient.standardTokenResponse = TokenResponseData(
            accessToken: "oauth-token",
            refreshToken: "refresh-token",
            tokenType: "Bearer",
            expiresIn: 3600,
            scope: "read write"
        )

        let token = try await authClient.login(credentials: credentials)

        XCTAssertEqual(token.accessToken, "oauth-token")
        XCTAssertEqual(token.refreshToken, "refresh-token")
        XCTAssertEqual(token.tokenType, "Bearer")
        XCTAssertEqual(token.expiresIn, 3600)
        XCTAssertEqual(token.scope, "read write")
        XCTAssertEqual(mockNetworkClient.lastRequestURL?.path, "/auth/login")
    }

    func testRegisterWithStandardOAuthFormat() async throws {
        let registration = AuthRegistration(
            username: "newuser",
            email: "newuser@example.com",
            password: "password123"
        )

        mockNetworkClient.standardTokenResponse = TokenResponseData(
            accessToken: "new-token",
            refreshToken: "new-refresh",
            tokenType: "Bearer",
            expiresIn: 3600,
            scope: nil
        )

        let token = try await authClient.register(registration: registration)

        XCTAssertEqual(token.accessToken, "new-token")
        XCTAssertEqual(token.refreshToken, "new-refresh")
        XCTAssertEqual(mockNetworkClient.lastRequestURL?.path, "/auth/register")
    }

    func testValidateToken() async throws {
        let token = AuthToken(accessToken: "test-token", userId: "456")

        mockNetworkClient.emptyResponse = EmptyResponseData()

        let isValid = try await authClient.validateToken(token)

        XCTAssertTrue(isValid)
        XCTAssertEqual(mockNetworkClient.lastRequestURL?.path, "/auth/validate")
        XCTAssertEqual(mockNetworkClient.lastHeaders?["Authorization"], "Bearer test-token")
    }

    func testValidateTokenUnauthorized() async throws {
        let token = AuthToken(accessToken: "invalid-token")

        mockNetworkClient.failureError = AuthError.unauthorized

        let isValid = try await authClient.validateToken(token)

        XCTAssertFalse(isValid)
    }

    func testRefreshTokenWithRefreshToken() async throws {
        let token = AuthToken(
            accessToken: "old-token",
            refreshToken: "refresh-token",
            userId: "999"
        )

        mockNetworkClient.standardTokenResponse = TokenResponseData(
            accessToken: "new-token",
            refreshToken: "new-refresh",
            tokenType: "Bearer",
            expiresIn: 7200,
            scope: nil
        )

        let refreshedToken = try await authClient.refreshToken(token)

        XCTAssertEqual(refreshedToken.accessToken, "new-token")
        XCTAssertEqual(refreshedToken.refreshToken, "new-refresh")
        XCTAssertEqual(refreshedToken.userId, "999") // userId should be preserved
        XCTAssertEqual(mockNetworkClient.lastRequestURL?.path, "/auth/refresh")
    }

    func testRefreshTokenWithoutRefreshToken() async throws {
        let token = AuthToken(accessToken: "test-token", refreshToken: nil, userId: "123")

        // When no refresh token, validation is called
        mockNetworkClient.emptyResponse = EmptyResponseData()

        let refreshedToken = try await authClient.refreshToken(token)

        XCTAssertEqual(refreshedToken.accessToken, "test-token")
        XCTAssertEqual(refreshedToken.userId, "123")
        XCTAssertEqual(refreshedToken, token)
    }

    func testRefreshTokenFailsWhenTokenInvalid() async throws {
        let token = AuthToken(accessToken: "invalid-token", refreshToken: nil)

        mockNetworkClient.failureError = AuthError.unauthorized

        do {
            _ = try await authClient.refreshToken(token)
            XCTFail("Expected AuthError.noToken")
        } catch AuthError.noToken {
            // Expected
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testGetProfile() async throws {
        let token = AuthToken(accessToken: "test-token")

        mockNetworkClient.userProfileResponse = UserProfile(
            id: 123,
            username: "testuser",
            email: "test@example.com",
            isAdmin: false,
            createdAt: "2023-01-01T00:00:00Z"
        )

        let profile = try await authClient.getProfile(token: token)

        XCTAssertEqual(profile.id, 123)
        XCTAssertEqual(profile.username, "testuser")
        XCTAssertEqual(profile.email, "test@example.com")
        XCTAssertFalse(profile.isAdmin)
        XCTAssertEqual(mockNetworkClient.lastRequestURL?.path, "/profile")
    }

    func testListUsers() async throws {
        let token = AuthToken(accessToken: "admin-token")

        mockNetworkClient.userListResponse = UserListResponseData(users: [
            UserProfile(id: 1, username: "user1", email: "user1@example.com", isAdmin: false, createdAt: nil),
            UserProfile(id: 2, username: "admin", email: "admin@example.com", isAdmin: true, createdAt: nil)
        ])

        let users = try await authClient.listUsers(token: token)

        XCTAssertEqual(users.count, 2)
        XCTAssertEqual(users[0].username, "user1")
        XCTAssertEqual(users[1].username, "admin")
        XCTAssertTrue(users[1].isAdmin)
        XCTAssertEqual(mockNetworkClient.lastRequestURL?.path, "/admin/users")
    }

    // MARK: - Custom Response Mapping Tests

    func testLoginWithCustomResponseMapping() async throws {
        // Set up config with custom response mapping (like test server format)
        let customConfig = try! AuthConfig(
            baseURL: URL(string: "https://api.example.com")!,
            endpoints: TestServerConfiguration.endpoints,
            responseMapping: TestServerConfiguration.responseMapping
        )
        let customClient = AuthClient(config: customConfig, networkClient: mockNetworkClient)

        let credentials = AuthCredentials(username: "testuser", password: "testpass")

        // The custom format should be parsed using ResponseMappingConfiguration
        mockNetworkClient.rawJsonResponse = [
            "token": "custom-token",
            "refresh_token": "custom-refresh",
            "user_id": 123
        ]

        // Note: This test validates that the config is set up correctly
        // The actual custom parsing is tested in ResponseMappingTests
        XCTAssertNotNil(customConfig.responseMapping)
        XCTAssertEqual(customConfig.responseMapping?.login?.tokenPath, "token")
    }
}

class MockNetworkClient: NetworkClient {
    var standardTokenResponse: TokenResponseData?
    var userProfileResponse: UserProfile?
    var userListResponse: UserListResponseData?
    var emptyResponse: EmptyResponseData?
    var rawJsonResponse: [String: Any]?
    var validationResponse: ValidationResponseData?

    var failureError: Error?
    var requestCount = 0

    var lastRequestURL: URL?
    var lastMethod: HTTPMethod?
    var lastHeaders: [String: String]?
    var lastBody: Data?

    func request<T: Codable>(url: URL, method: HTTPMethod, headers: [String: String]?, body: Data?) async throws -> T {
        lastRequestURL = url
        lastMethod = method
        lastHeaders = headers
        lastBody = body

        requestCount += 1

        if let error = failureError {
            throw error
        }

        let responseTypeName = String(describing: T.self)

        if T.self == JSONValue.self {
            if let rawJsonResponse {
                let data = try JSONSerialization.data(withJSONObject: rawJsonResponse)
                return try JSONDecoder().decode(T.self, from: data)
            }
            if let response = standardTokenResponse {
                let data = try JSONEncoder().encode(response)
                return try JSONDecoder().decode(T.self, from: data)
            }
        }

        if responseTypeName.contains("ValidationResponse") {
            let data = try validationResponse.map { try JSONEncoder().encode($0) } ?? Data("{}".utf8)
            return try JSONDecoder().decode(T.self, from: data)
        }

        if responseTypeName.contains("TokenResponse"), let response = standardTokenResponse {
            let data = try JSONEncoder().encode(response)
            return try JSONDecoder().decode(T.self, from: data)
        }

        if responseTypeName.contains("UserProfile"), let response = userProfileResponse {
            let data = try JSONEncoder().encode(response)
            return try JSONDecoder().decode(T.self, from: data)
        }

        if responseTypeName.contains("UserListResponse"), let response = userListResponse {
            let data = try JSONEncoder().encode(response)
            return try JSONDecoder().decode(T.self, from: data)
        }

        if responseTypeName.contains("EmptyResponse") {
            let response = EmptyResponseData()
            let data = try JSONEncoder().encode(response)
            return try JSONDecoder().decode(T.self, from: data)
        }

        throw AuthError.invalidResponse
    }
}

struct TokenResponseData: Codable {
    let accessToken: String
    let refreshToken: String?
    let tokenType: String?
    let expiresIn: TimeInterval?
    let scope: String?

    private enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
        case scope
    }
}

struct ValidationResponseData: Codable {
    let valid: Bool
    let userId: Int?

    private enum CodingKeys: String, CodingKey {
        case valid
        case userId = "user_id"
    }
}

struct UserListResponseData: Codable {
    let users: [UserProfile]
}

struct EmptyResponseData: Codable {}

// MARK: - Convenience Tests

extension AuthClientTests {
    func testTokenTypeDefaultsToBearer() async throws {
        let credentials = AuthCredentials(username: "testuser", password: "testpass")

        mockNetworkClient.standardTokenResponse = TokenResponseData(
            accessToken: "test-token",
            refreshToken: nil,
            tokenType: nil, // Not provided
            expiresIn: nil,
            scope: nil
        )

        let token = try await authClient.login(credentials: credentials)

        XCTAssertEqual(token.tokenType, "Bearer")
    }
}
