import XCTest
@testable import AuthKit

@available(iOS 15.0, macOS 12.0, *)
final class ConvenienceRequestTests: XCTestCase {

    // MARK: - Test Helpers

    private func createAuthenticatedManager() async -> AuthManager {
        let mockClient = MockAuthClient()
        let mockStorage = InMemoryTokenStorage()

        // Store a valid token
        let token = AuthToken(
            accessToken: "test-access-token",
            refreshToken: "test-refresh-token",
            tokenType: "Bearer",
            expiresIn: 3600,
            scope: nil,
            userId: "123"
        )
        try? await mockStorage.store(token)

        let manager = await MainActor.run {
            AuthManager(client: mockClient, storage: mockStorage)
        }

        // Wait for token to load
        try? await Task.sleep(nanoseconds: 100_000_000)

        return manager
    }

    private func createUnauthenticatedManager() async -> AuthManager {
        let mockClient = MockAuthClient()
        let mockStorage = InMemoryTokenStorage()

        return await MainActor.run {
            AuthManager(client: mockClient, storage: mockStorage)
        }
    }

    // MARK: - AuthenticatedRequestBuilder Tests

    func testRequestBuilderCreatesValidRequest() throws {
        let token = AuthToken(
            accessToken: "test-token",
            tokenType: "Bearer"
        )

        let url = URL(string: "https://api.example.com/users")!
        let request = try AuthenticatedRequestBuilder(token: token)
            .url(url)
            .method(.GET)
            .build()

        XCTAssertEqual(request.url, url)
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-token")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/json")
    }

    func testRequestBuilderWithPOSTAndJSONBody() throws {
        let token = AuthToken(
            accessToken: "test-token",
            tokenType: "Bearer"
        )

        struct TestBody: Codable {
            let name: String
            let email: String
        }

        let body = TestBody(name: "John", email: "john@example.com")
        let url = URL(string: "https://api.example.com/users")!

        let request = try AuthenticatedRequestBuilder(token: token)
            .url(url)
            .method(.POST)
            .jsonBody(body)
            .build()

        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertNotNil(request.httpBody)

        // Verify body content
        let decodedBody = try JSONDecoder().decode(TestBody.self, from: request.httpBody!)
        XCTAssertEqual(decodedBody.name, "John")
        XCTAssertEqual(decodedBody.email, "john@example.com")
    }

    func testRequestBuilderWithDictionaryBody() throws {
        let token = AuthToken(
            accessToken: "test-token",
            tokenType: "Bearer"
        )

        let url = URL(string: "https://api.example.com/data")!
        let dictionary: [String: Any] = ["key": "value", "number": 42]

        let request = try AuthenticatedRequestBuilder(token: token)
            .url(url)
            .method(.PUT)
            .jsonBody(dictionary)
            .build()

        XCTAssertEqual(request.httpMethod, "PUT")
        XCTAssertNotNil(request.httpBody)

        let parsedBody = try JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any]
        XCTAssertEqual(parsedBody?["key"] as? String, "value")
        XCTAssertEqual(parsedBody?["number"] as? Int, 42)
    }

    func testRequestBuilderWithCustomHeaders() throws {
        let token = AuthToken(
            accessToken: "test-token",
            tokenType: "Bearer"
        )

        let url = URL(string: "https://api.example.com/data")!
        let request = try AuthenticatedRequestBuilder(token: token)
            .url(url)
            .method(.GET)
            .header("X-Custom-Header", "custom-value")
            .header("X-Another-Header", "another-value")
            .build()

        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Custom-Header"), "custom-value")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Another-Header"), "another-value")
        // Authorization should still be present
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-token")
    }

    func testRequestBuilderWithMultipleHeaders() throws {
        let token = AuthToken(
            accessToken: "test-token",
            tokenType: "Bearer"
        )

        let url = URL(string: "https://api.example.com/data")!
        let customHeaders = [
            "X-Request-ID": "12345",
            "X-API-Version": "2.0"
        ]

        let request = try AuthenticatedRequestBuilder(token: token)
            .url(url)
            .method(.GET)
            .headers(customHeaders)
            .build()

        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Request-ID"), "12345")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-API-Version"), "2.0")
    }

    func testRequestBuilderWithTimeout() throws {
        let token = AuthToken(
            accessToken: "test-token",
            tokenType: "Bearer"
        )

        let url = URL(string: "https://api.example.com/data")!
        let request = try AuthenticatedRequestBuilder(token: token)
            .url(url)
            .method(.GET)
            .timeout(120)
            .build()

        XCTAssertEqual(request.timeoutInterval, 120)
    }

    func testRequestBuilderWithCachePolicy() throws {
        let token = AuthToken(
            accessToken: "test-token",
            tokenType: "Bearer"
        )

        let url = URL(string: "https://api.example.com/data")!
        let request = try AuthenticatedRequestBuilder(token: token)
            .url(url)
            .method(.GET)
            .cachePolicy(.reloadIgnoringLocalCacheData)
            .build()

        XCTAssertEqual(request.cachePolicy, .reloadIgnoringLocalCacheData)
    }

    func testRequestBuilderThrowsWithoutURL() {
        let token = AuthToken(
            accessToken: "test-token",
            tokenType: "Bearer"
        )

        XCTAssertThrowsError(try AuthenticatedRequestBuilder(token: token)
            .method(.GET)
            .build()
        ) { error in
            XCTAssertTrue(error is AuthError)
            if case AuthError.invalidURL = error {
                // Expected error
            } else {
                XCTFail("Expected AuthError.invalidURL")
            }
        }
    }

    func testRequestBuilderStaticMethods() throws {
        let token = AuthToken(accessToken: "test-token", tokenType: "Bearer")
        let url = URL(string: "https://api.example.com/users")!

        let getRequest = try AuthenticatedRequestBuilder.get(url, token: token).build()
        XCTAssertEqual(getRequest.httpMethod, "GET")

        let postRequest = try AuthenticatedRequestBuilder.post(url, token: token).build()
        XCTAssertEqual(postRequest.httpMethod, "POST")

        let putRequest = try AuthenticatedRequestBuilder.put(url, token: token).build()
        XCTAssertEqual(putRequest.httpMethod, "PUT")

        let patchRequest = try AuthenticatedRequestBuilder.patch(url, token: token).build()
        XCTAssertEqual(patchRequest.httpMethod, "PATCH")

        let deleteRequest = try AuthenticatedRequestBuilder.delete(url, token: token).build()
        XCTAssertEqual(deleteRequest.httpMethod, "DELETE")
    }

    // MARK: - AuthManager requestBuilder() Tests

    func testAuthManagerRequestBuilderWhenAuthenticated() async throws {
        let manager = await createAuthenticatedManager()

        let builder = try await MainActor.run {
            try manager.requestBuilder()
        }

        let url = URL(string: "https://api.example.com/data")!
        let request = try builder.url(url).method(.GET).build()

        XCTAssertEqual(request.url, url)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-access-token")
    }

    func testAuthManagerRequestBuilderWhenUnauthenticated() async throws {
        let manager = await createUnauthenticatedManager()

        do {
            _ = try await MainActor.run {
                try manager.requestBuilder()
            }
            XCTFail("Expected AuthError.noToken")
        } catch {
            XCTAssertTrue(error is AuthError)
            if case AuthError.noToken = error {
                // Expected
            } else {
                XCTFail("Expected AuthError.noToken, got \(error)")
            }
        }
    }

    // MARK: - Convenience Method Error Tests

    func testGetThrowsNoTokenWhenUnauthenticated() async throws {
        let manager = await createUnauthenticatedManager()

        do {
            let _: TestResponse = try await manager.get(URL(string: "https://api.example.com/data")!)
            XCTFail("Expected AuthError.noToken")
        } catch {
            if case AuthError.noToken = error {
                // Expected
            } else {
                XCTFail("Expected AuthError.noToken, got \(error)")
            }
        }
    }

    func testPostThrowsNoTokenWhenUnauthenticated() async throws {
        let manager = await createUnauthenticatedManager()

        struct TestRequest: Codable {
            let name: String
        }

        do {
            let _: TestResponse = try await manager.post(
                URL(string: "https://api.example.com/data")!,
                body: TestRequest(name: "test")
            )
            XCTFail("Expected AuthError.noToken")
        } catch {
            if case AuthError.noToken = error {
                // Expected
            } else {
                XCTFail("Expected AuthError.noToken, got \(error)")
            }
        }
    }

    func testDeleteThrowsNoTokenWhenUnauthenticated() async throws {
        let manager = await createUnauthenticatedManager()

        do {
            try await manager.delete(URL(string: "https://api.example.com/data/123")!)
            XCTFail("Expected AuthError.noToken")
        } catch {
            if case AuthError.noToken = error {
                // Expected
            } else {
                XCTFail("Expected AuthError.noToken, got \(error)")
            }
        }
    }
}

// MARK: - Test Helpers

private struct TestResponse: Codable {
    let id: Int
    let message: String
}

@available(iOS 13.0, macOS 10.15, *)

@available(iOS 13.0, macOS 10.15, *)
private class MockAuthClient: AuthClientProtocol {
    var shouldSucceed = true

    func login(credentials: AuthCredentials) async throws -> AuthToken {
        return AuthToken(accessToken: "mock-token", tokenType: "Bearer")
    }

    func register(registration: AuthRegistration) async throws -> AuthToken {
        return AuthToken(accessToken: "mock-token", tokenType: "Bearer")
    }

    func refreshToken(_ token: AuthToken) async throws -> AuthToken {
        if shouldSucceed {
            return AuthToken(
                accessToken: "refreshed-token",
                refreshToken: token.refreshToken,
                tokenType: "Bearer",
                expiresIn: 3600
            )
        }
        throw AuthError.unauthorized
    }

    func logout(token: AuthToken) async throws {}

    func validateToken(_ token: AuthToken) async throws -> Bool {
        return shouldSucceed
    }

    func getProfile(token: AuthToken) async throws -> UserProfile {
        return UserProfile(id: 1, username: "test", email: "test@example.com", isAdmin: false, createdAt: nil)
    }

    func listUsers(token: AuthToken) async throws -> [UserProfile] {
        return []
    }

    func verifyEmail(token: String) async throws -> VerifyEmailResponse {
        return VerifyEmailResponse(success: true, message: "Verified", token: nil, userId: nil)
    }

    func resendVerificationEmail(email: String) async throws -> ResendVerificationResponse {
        return ResendVerificationResponse(success: true, message: "Sent")
    }

    func forgotPassword(email: String) async throws -> ForgotPasswordResponse {
        return ForgotPasswordResponse(success: true, message: "Sent")
    }

    func resetPassword(token: String, newPassword: String) async throws -> ResetPasswordResponse {
        return ResetPasswordResponse(success: true, message: "Reset")
    }

    func changePassword(token: AuthToken, currentPassword: String, newPassword: String) async throws -> ChangePasswordResponse {
        return ChangePasswordResponse(success: true, message: "Changed")
    }
}
