import XCTest
@testable import AuthKit

@available(iOS 15.0, macOS 12.0, *)
final class TokenTimestampTests: XCTestCase {

    // MARK: - isLocallyExpired Tests

    func testIsLocallyExpiredWithFreshToken() {
        // Token created just now with 1 hour expiry
        let token = AuthToken(
            accessToken: "test-token",
            expiresIn: 3600,  // 1 hour
            createdAt: Date()
        )

        // Should not be locally expired with default buffer
        XCTAssertFalse(token.isLocallyExpired())
        XCTAssertFalse(token.isLocallyExpired(buffer: 30))
    }

    func testIsLocallyExpiredWithExpiredToken() {
        // Token created 2 hours ago with 1 hour expiry
        let twoHoursAgo = Date().addingTimeInterval(-7200)
        let token = AuthToken(
            accessToken: "test-token",
            expiresIn: 3600,  // 1 hour
            createdAt: twoHoursAgo
        )

        // Should be locally expired
        XCTAssertTrue(token.isLocallyExpired())
        XCTAssertTrue(token.isLocallyExpired(buffer: 0))
        XCTAssertTrue(token.isLocallyExpired(buffer: 30))
    }

    func testIsLocallyExpiredWithTokenNearExpiry() {
        // Token expires in 20 seconds (created 3580 seconds ago with 3600 expiry)
        let createdAt = Date().addingTimeInterval(-3580)
        let token = AuthToken(
            accessToken: "test-token",
            expiresIn: 3600,  // 1 hour
            createdAt: createdAt
        )

        // With default 30-second buffer, should be considered expired
        XCTAssertTrue(token.isLocallyExpired())
        XCTAssertTrue(token.isLocallyExpired(buffer: 30))

        // With 10-second buffer, should NOT be expired (still has 20s left)
        XCTAssertFalse(token.isLocallyExpired(buffer: 10))

        // With 0 buffer, should NOT be expired
        XCTAssertFalse(token.isLocallyExpired(buffer: 0))
    }

    func testIsLocallyExpiredWithoutExpiresIn() {
        // Token with no expiration time
        let token = AuthToken(
            accessToken: "test-token",
            expiresIn: nil,
            createdAt: Date().addingTimeInterval(-86400)  // Created 1 day ago
        )

        // Should not be considered locally expired if no expiresIn
        XCTAssertFalse(token.isLocallyExpired())
        XCTAssertFalse(token.isLocallyExpired(buffer: 30))
    }

    func testIsLocallyExpiredWithCustomBuffer() {
        // Token created 55 minutes ago with 1 hour expiry (5 minutes remaining)
        let createdAt = Date().addingTimeInterval(-3300)
        let token = AuthToken(
            accessToken: "test-token",
            expiresIn: 3600,
            createdAt: createdAt
        )

        // With 5-minute buffer (300s), should be considered expired
        XCTAssertTrue(token.isLocallyExpired(buffer: 300))

        // With 4-minute buffer (240s), should NOT be expired
        XCTAssertFalse(token.isLocallyExpired(buffer: 240))
    }

    // MARK: - timeUntilExpiry Tests

    func testTimeUntilExpiryWithFreshToken() {
        let token = AuthToken(
            accessToken: "test-token",
            expiresIn: 3600,  // 1 hour
            createdAt: Date()
        )

        let timeRemaining = token.timeUntilExpiry
        XCTAssertNotNil(timeRemaining)
        // Should be close to 3600 (allowing for test execution time)
        XCTAssertTrue(timeRemaining! > 3590 && timeRemaining! <= 3600)
    }

    func testTimeUntilExpiryWithExpiredToken() {
        let twoHoursAgo = Date().addingTimeInterval(-7200)
        let token = AuthToken(
            accessToken: "test-token",
            expiresIn: 3600,
            createdAt: twoHoursAgo
        )

        let timeRemaining = token.timeUntilExpiry
        XCTAssertNotNil(timeRemaining)
        // Should be negative (expired about 1 hour ago)
        XCTAssertTrue(timeRemaining! < 0)
        XCTAssertTrue(timeRemaining! < -3500)  // About -3600
    }

    func testTimeUntilExpiryWithNoExpiration() {
        let token = AuthToken(
            accessToken: "test-token",
            expiresIn: nil
        )

        XCTAssertNil(token.timeUntilExpiry)
    }

    // MARK: - isLocallyValid Tests

    func testIsLocallyValidWithFreshToken() {
        let token = AuthToken(
            accessToken: "test-token",
            expiresIn: 3600,
            createdAt: Date()
        )

        XCTAssertTrue(token.isLocallyValid)
    }

    func testIsLocallyValidWithExpiredToken() {
        let twoHoursAgo = Date().addingTimeInterval(-7200)
        let token = AuthToken(
            accessToken: "test-token",
            expiresIn: 3600,
            createdAt: twoHoursAgo
        )

        XCTAssertFalse(token.isLocallyValid)
    }

    func testIsLocallyValidWithTokenNearExpiry() {
        // Token expires in 20 seconds
        let createdAt = Date().addingTimeInterval(-3580)
        let token = AuthToken(
            accessToken: "test-token",
            expiresIn: 3600,
            createdAt: createdAt
        )

        // With default buffer, should NOT be valid
        XCTAssertFalse(token.isLocallyValid)
    }

    // MARK: - Default Buffer Tests

    func testDefaultExpiryBuffer() {
        XCTAssertEqual(AuthToken.defaultExpiryBuffer, 30)
    }

    // MARK: - isExpired vs isLocallyExpired Comparison

    func testIsExpiredVsIsLocallyExpired() {
        // Token expires in 25 seconds
        let createdAt = Date().addingTimeInterval(-3575)
        let token = AuthToken(
            accessToken: "test-token",
            expiresIn: 3600,
            createdAt: createdAt
        )

        // isExpired (no buffer) should be false - still has 25s
        XCTAssertFalse(token.isExpired)

        // isLocallyExpired (30s buffer) should be true - within buffer window
        XCTAssertTrue(token.isLocallyExpired())
    }

    // MARK: - Edge Cases

    func testIsLocallyExpiredWithZeroExpiresIn() {
        let token = AuthToken(
            accessToken: "test-token",
            expiresIn: 0,
            createdAt: Date()
        )

        // Token with 0 expiresIn should be considered expired
        XCTAssertTrue(token.isLocallyExpired(buffer: 0))
        XCTAssertTrue(token.isLocallyExpired())
    }

    func testIsLocallyExpiredWithVeryLongExpiry() {
        let token = AuthToken(
            accessToken: "test-token",
            expiresIn: 86400 * 365,  // 1 year
            createdAt: Date()
        )

        XCTAssertFalse(token.isLocallyExpired())
        XCTAssertTrue(token.isLocallyValid)
    }

    // MARK: - AuthManager Validation Tests

    func testValidateCurrentTokenSkipsNetworkCallWhenLocallyValid() async throws {
        let mockClient = TrackingMockNetworkClient()
        let mockStorage = InMemoryTokenStorage()

        // Create a token that is locally valid (1 hour expiry, just created)
        let freshToken = AuthToken(
            accessToken: "fresh-token",
            refreshToken: nil,
            expiresIn: 3600,  // 1 hour
            createdAt: Date()
        )
        try await mockStorage.store(freshToken)

        // Set up validation response in case it's called
        mockClient.validationResponse = ValidationResponseData(valid: true, userId: nil)

        let config = try AuthConfig(
            baseURL: URL(string: "https://api.example.com")!,
            endpoints: .default
        )
        let client = AuthClient(config: config, networkClient: mockClient)

        let authManager = await MainActor.run {
            AuthManager(client: client, storage: mockStorage)
        }

        // Wait for token to be loaded
        try await Task.sleep(nanoseconds: 100_000_000)

        // Validate without forcing server validation
        let isValid = try await authManager.validateCurrentToken()

        XCTAssertTrue(isValid)
        // Should NOT have made a network call because token is locally valid
        XCTAssertEqual(mockClient.requestCount, 0, "Should not make network call for locally valid token")
    }

    func testValidateCurrentTokenMakesNetworkCallWhenForced() async throws {
        let mockClient = TrackingMockNetworkClient()
        let mockStorage = InMemoryTokenStorage()

        // Create a token that is locally valid
        let freshToken = AuthToken(
            accessToken: "fresh-token",
            refreshToken: nil,
            expiresIn: 3600,
            createdAt: Date()
        )
        try await mockStorage.store(freshToken)

        // Set up validation response
        mockClient.validationResponse = ValidationResponseData(valid: true, userId: nil)

        let config = try AuthConfig(
            baseURL: URL(string: "https://api.example.com")!,
            endpoints: .default
        )
        let client = AuthClient(config: config, networkClient: mockClient)

        let authManager = await MainActor.run {
            AuthManager(client: client, storage: mockStorage)
        }

        // Wait for token to be loaded
        try await Task.sleep(nanoseconds: 100_000_000)

        // Force server validation
        let isValid = try await authManager.validateCurrentToken(forceServerValidation: true)

        XCTAssertTrue(isValid)
        // SHOULD have made a network call because we forced it
        XCTAssertGreaterThan(mockClient.requestCount, 0, "Should make network call when forceServerValidation is true")
    }

    func testValidateCurrentTokenMakesNetworkCallWhenLocallyExpired() async throws {
        let mockClient = TrackingMockNetworkClient()
        let mockStorage = InMemoryTokenStorage()

        // Create a token that is locally expired (created 2 hours ago with 1 hour expiry)
        let expiredToken = AuthToken(
            accessToken: "expired-token",
            refreshToken: nil,
            expiresIn: 3600,
            createdAt: Date().addingTimeInterval(-7200)  // 2 hours ago
        )
        try await mockStorage.store(expiredToken)

        // Set up validation response for Ruby server (no refresh token)
        mockClient.validationResponse = ValidationResponseData(valid: true, userId: nil)

        let config = try AuthConfig(
            baseURL: URL(string: "https://api.example.com")!,
            endpoints: TestServerConfiguration.endpoints
        )
        let client = AuthClient(config: config, networkClient: mockClient)

        let authManager = await MainActor.run {
            AuthManager(client: client, storage: mockStorage)
        }

        // Wait for token to be loaded
        try await Task.sleep(nanoseconds: 100_000_000)

        // Validate without forcing - should still make network call because token is expired
        let isValid = try await authManager.validateCurrentToken()

        XCTAssertTrue(isValid)
        // Should have made a network call because token is locally expired
        XCTAssertGreaterThan(mockClient.requestCount, 0, "Should make network call for locally expired token")
    }

    func testValidateCurrentTokenMakesNetworkCallWhenNearExpiry() async throws {
        let mockClient = TrackingMockNetworkClient()
        let mockStorage = InMemoryTokenStorage()

        // Create a token that expires in 20 seconds (within 30-second buffer)
        let nearExpiryToken = AuthToken(
            accessToken: "near-expiry-token",
            refreshToken: nil,
            expiresIn: 3600,
            createdAt: Date().addingTimeInterval(-3580)  // 20 seconds until expiry
        )
        try await mockStorage.store(nearExpiryToken)

        // Set up validation response
        mockClient.validationResponse = ValidationResponseData(valid: true, userId: nil)

        let config = try AuthConfig(
            baseURL: URL(string: "https://api.example.com")!,
            endpoints: TestServerConfiguration.endpoints
        )
        let client = AuthClient(config: config, networkClient: mockClient)

        let authManager = await MainActor.run {
            AuthManager(client: client, storage: mockStorage)
        }

        // Wait for token to be loaded
        try await Task.sleep(nanoseconds: 100_000_000)

        // Token is within buffer window, should make network call
        let isValid = try await authManager.validateCurrentToken()

        XCTAssertTrue(isValid)
        // Should have made a network call because token is within expiry buffer
        XCTAssertGreaterThan(mockClient.requestCount, 0, "Should make network call for token near expiry")
    }
}

// MARK: - Test Helpers

@available(iOS 13.0, macOS 10.15, *)

@available(iOS 13.0, macOS 10.15, *)
class TrackingMockNetworkClient: NetworkClient {
    var validationResponse: ValidationResponseData?
    var standardTokenResponse: TokenResponseData?
    var requestCount = 0
    var failureError: Error?

    var lastRequestURL: URL?
    var lastMethod: HTTPMethod?
    var lastHeaders: [String: String]?

    func request<T: Codable>(url: URL, method: HTTPMethod, headers: [String: String]?, body: Data?) async throws -> T {
        lastRequestURL = url
        lastMethod = method
        lastHeaders = headers
        requestCount += 1

        if let error = failureError {
            throw error
        }

        let responseTypeName = String(describing: T.self)

        if responseTypeName.contains("ValidationResponse") {
            let data = try validationResponse.map { try JSONEncoder().encode($0) } ?? Data("{}".utf8)
            return try JSONDecoder().decode(T.self, from: data)
        }

        if T.self == JSONValue.self || responseTypeName.contains("TokenResponse"),
           let response = standardTokenResponse {
            let data = try JSONEncoder().encode(response)
            return try JSONDecoder().decode(T.self, from: data)
        }

        // Return empty response for other types
        if responseTypeName.contains("Empty") {
            let emptyData = "{}".data(using: .utf8)!
            return try JSONDecoder().decode(T.self, from: emptyData)
        }

        throw AuthError.invalidResponse
    }
}
