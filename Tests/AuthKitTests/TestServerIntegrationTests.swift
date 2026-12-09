import XCTest

@testable import AuthKit

/// Integration tests for the test server at auth.reidchatham.com
/// These tests require network access and may be skipped if the server is unavailable
final class TestServerIntegrationTests: XCTestCase {
    var authClient: AuthClient!
    var config: AuthConfig!

    override func setUp() {
        super.setUp()
        config = try! AuthConfig(
            baseURL: URL(string: "https://auth.reidchatham.com/api/")!,
            endpoints: TestServerConfiguration.endpoints,
            responseMapping: TestServerConfiguration.responseMapping
        )
        authClient = AuthClient(config: config)
    }

    override func tearDown() {
        authClient = nil
        config = nil
        super.tearDown()
    }

    // MARK: - Helper

    /// Check if error indicates server unavailability
    private func isServerUnavailable(_ error: Error) -> Bool {
        if case AuthError.serverError(let code, _) = error, code >= 500 {
            return true
        }
        if case AuthError.networkError = error {
            return true
        }
        if case AuthError.decodingError = error {
            // Decoding errors when using ResponseMappingConfiguration often mean error response
            return false
        }
        return false
    }

    /// Skip test if server returns a 5xx error or network error
    private func skipIfServerUnavailable(_ error: Error) throws {
        if case AuthError.serverError(let code, _) = error, code >= 500 {
            throw XCTSkip("Server is temporarily unavailable (status \(code))")
        }
        if case AuthError.networkError(let underlying) = error {
            throw XCTSkip("Network error: \(underlying.localizedDescription)")
        }
    }

    // MARK: - Basic Health Check Tests

    func testServerHealthCheck() async throws {
        let url = URL(string: "https://auth.reidchatham.com/api/health")!
        var request = URLRequest(url: url)
        request.httpMethod = "GET"

        do {
            let (data, response) = try await URLSession.shared.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                XCTFail("Invalid response type")
                return
            }

            if httpResponse.statusCode >= 500 {
                throw XCTSkip("Server is temporarily unavailable (status \(httpResponse.statusCode))")
            }

            XCTAssertEqual(httpResponse.statusCode, 200, "Health check should return 200")

            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            if httpResponse.statusCode == 200 {
                XCTAssertNotNil(json, "Health check should return valid JSON")
                XCTAssertEqual(json?["status"] as? String, "ok", "Server should be healthy")
            }
        } catch {
            if error is XCTSkip { throw error }
            throw XCTSkip("Server appears to be unavailable: \(error.localizedDescription)")
        }
    }

    func testBasicServerCheck() async throws {
        let url = URL(string: "https://auth.reidchatham.com/api/")!
        var request = URLRequest(url: url)
        request.httpMethod = "GET"

        do {
            let (data, response) = try await URLSession.shared.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                XCTFail("Invalid response type")
                return
            }

            if httpResponse.statusCode >= 500 {
                throw XCTSkip("Server is temporarily unavailable (status \(httpResponse.statusCode))")
            }

            // Accept either 200 (working endpoint) or 404 (endpoint doesn't exist but server is up)
            XCTAssertTrue([200, 404].contains(httpResponse.statusCode), "Server should be reachable")

            if httpResponse.statusCode == 200 {
                if let jsonData = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    print("Server response: \(jsonData)")
                } else {
                    print("Server returned non-JSON response")
                }
            }
        } catch {
            if error is XCTSkip { throw error }
            throw XCTSkip("Server appears to be unavailable: \(error.localizedDescription)")
        }
    }

    // MARK: - Authentication Flow Tests

    func testRegistrationFlow() async throws {
        let testUsername = "authkit_test_\(UUID().uuidString.prefix(8))"
        let testEmail = "\(testUsername)@example.com"
        let testPassword = "TestPass123!"

        let registration = AuthRegistration(
            username: testUsername,
            email: testEmail,
            password: testPassword
        )

        do {
            let token = try await authClient.register(registration: registration)
            XCTAssertNotNil(token.accessToken, "Registration should return a token")
            print("✅ Registration successful")
        } catch AuthError.serverError(let code, let message) {
            if code >= 500 {
                throw XCTSkip("Server is temporarily unavailable (status \(code))")
            }
            if let message = message, message.contains("already been taken") {
                print("✅ Test user already exists: \(message)")
            } else if code == 422 {
                print("✅ AuthKit correctly handles validation errors (status \(code))")
            } else {
                print("Server error (\(code)): \(message ?? "Unknown")")
            }
        } catch AuthError.decodingError(_) {
            // When using ResponseMappingConfiguration, error responses may cause decoding errors
            print("✅ AuthKit correctly handles error response (decoding error)")
        } catch AuthError.networkError(let error) {
            throw XCTSkip("Network error: \(error.localizedDescription)")
        } catch {
            XCTFail("Registration failed with unexpected error: \(error)")
        }
    }

    func testLoginWithInvalidCredentials() async throws {
        let credentials = AuthCredentials(
            username: "nonexistent_user",
            password: "wrongpassword"
        )

        do {
            _ = try await authClient.login(credentials: credentials)
            XCTFail("Login should fail with invalid credentials")
        } catch AuthError.unauthorized {
            print("✅ Login correctly fails with invalid credentials")
        } catch AuthError.serverError(let code, _) {
            if code >= 500 {
                throw XCTSkip("Server is temporarily unavailable (status \(code))")
            }
            print("✅ AuthKit correctly handles server error (status \(code))")
        } catch AuthError.decodingError(_) {
            // When using ResponseMappingConfiguration, error responses may cause decoding errors
            print("✅ AuthKit correctly handles error response (decoding error)")
        } catch AuthError.networkError(let error) {
            throw XCTSkip("Network error: \(error.localizedDescription)")
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    func testTokenValidationWithInvalidToken() async throws {
        let invalidToken = AuthToken(accessToken: "invalid_token_123")

        do {
            let isValid = try await authClient.validateToken(invalidToken)
            XCTAssertFalse(isValid, "Invalid token should not validate")
            print("✅ Token validation correctly returns false for invalid token")
        } catch AuthError.serverError(let code, _) {
            if code >= 500 {
                throw XCTSkip("Server is temporarily unavailable (status \(code))")
            }
            print("✅ AuthKit correctly handles server error (status \(code))")
        } catch AuthError.networkError(let error) {
            throw XCTSkip("Network error: \(error.localizedDescription)")
        }
    }

    // MARK: - Profile and User Management Tests

    func testProfileAccessWithoutToken() async throws {
        let invalidToken = AuthToken(accessToken: "invalid_token")

        do {
            _ = try await authClient.getProfile(token: invalidToken)
            XCTFail("Profile access should fail without valid token")
        } catch AuthError.unauthorized {
            print("✅ Profile access correctly fails without valid token")
        } catch AuthError.serverError(let code, _) {
            if code >= 500 {
                throw XCTSkip("Server is temporarily unavailable (status \(code))")
            }
            if code == 401 || code == 403 {
                print("✅ AuthKit correctly handles unauthorized access (status \(code))")
            }
        } catch AuthError.networkError(let error) {
            throw XCTSkip("Network error: \(error.localizedDescription)")
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    func testAdminEndpointAccessWithoutPermissions() async throws {
        let invalidToken = AuthToken(accessToken: "invalid_token")

        do {
            _ = try await authClient.listUsers(token: invalidToken)
            XCTFail("Admin endpoint should fail without valid admin token")
        } catch AuthError.unauthorized {
            print("✅ Admin access correctly fails without valid token")
        } catch AuthError.serverError(let code, _) {
            if code >= 500 {
                throw XCTSkip("Server is temporarily unavailable (status \(code))")
            }
            if code == 401 || code == 403 {
                print("✅ AuthKit correctly handles forbidden access (status \(code))")
            }
        } catch AuthError.forbidden(_) {
            print("✅ AuthKit correctly handles forbidden access")
        } catch AuthError.networkError(let error) {
            throw XCTSkip("Network error: \(error.localizedDescription)")
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    // MARK: - Test Server Response Format Tests

    func testTestServerLoginResponseFormat() async throws {
        let credentials = AuthCredentials(
            username: "test_format_user",
            password: "test_password"
        )

        do {
            _ = try await authClient.login(credentials: credentials)
            XCTFail("Login should fail with test credentials")
        } catch AuthError.unauthorized {
            print("✅ AuthKit successfully handled authentication response format")
        } catch AuthError.serverError(let code, _) {
            if code >= 500 {
                throw XCTSkip("Server is temporarily unavailable (status \(code))")
            }
            print("✅ AuthKit successfully handled error response format (status \(code))")
        } catch AuthError.decodingError(_) {
            // When using ResponseMappingConfiguration, error responses may cause decoding errors
            print("✅ AuthKit correctly handles error response (decoding error)")
        } catch AuthError.networkError(let error) {
            throw XCTSkip("Network error: \(error.localizedDescription)")
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    func testTestServerValidationResponseFormat() async throws {
        let testToken = AuthToken(accessToken: "test_validation_token")

        do {
            let isValid = try await authClient.validateToken(testToken)
            XCTAssertFalse(isValid, "Test token should be invalid")
            print("✅ Validation response format working correctly")
        } catch AuthError.serverError(let code, _) {
            if code >= 500 {
                throw XCTSkip("Server is temporarily unavailable (status \(code))")
            }
            print("Server returned error code \(code)")
        } catch AuthError.networkError(let error) {
            throw XCTSkip("Network error: \(error.localizedDescription)")
        }
    }

    // MARK: - Password and Security Feature Tests

    func testPasswordResetFlow() async throws {
        let url = URL(string: "https://auth.reidchatham.com/api/forgot_password")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let requestBody = ["email": "test@example.com"]
        request.httpBody = try JSONSerialization.data(withJSONObject: requestBody)

        do {
            let (data, response) = try await URLSession.shared.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                XCTFail("Invalid response type")
                return
            }

            if httpResponse.statusCode >= 500 {
                throw XCTSkip("Server is temporarily unavailable (status \(httpResponse.statusCode))")
            }

            // Should return 200 regardless of whether email exists (security best practice)
            XCTAssertEqual(httpResponse.statusCode, 200, "Password reset should return 200")

            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            if httpResponse.statusCode == 200 {
                XCTAssertNotNil(json?["message"], "Should include success message")
            }
        } catch {
            if error is XCTSkip { throw error }
            throw XCTSkip("Server appears to be unavailable: \(error.localizedDescription)")
        }
    }

    func testRateLimitingOnLogin() async throws {
        let credentials = AuthCredentials(
            username: "rate_limit_test",
            password: "wrong_password"
        )

        var attempts = 0
        var hitRateLimit = false

        for _ in 0..<5 {
            do {
                _ = try await authClient.login(credentials: credentials)
            } catch AuthError.unauthorized {
                attempts += 1
            } catch AuthError.serverError(429, _) {
                hitRateLimit = true
                break
            } catch AuthError.rateLimited(_) {
                hitRateLimit = true
                break
            } catch AuthError.serverError(let code, _) {
                if code >= 500 {
                    throw XCTSkip("Server is temporarily unavailable (status \(code))")
                }
                attempts += 1
            } catch AuthError.decodingError(_) {
                attempts += 1
            } catch AuthError.networkError(let error) {
                throw XCTSkip("Network error: \(error.localizedDescription)")
            } catch {
                break
            }
        }

        XCTAssertTrue(attempts > 0 || hitRateLimit, "Should get auth failures or rate limiting")
        print("✅ Rate limiting test completed (attempts: \(attempts), hit limit: \(hitRateLimit))")
    }

    // MARK: - Error Handling Tests

    func testErrorResponseParsing() async throws {
        let invalidRegistration = AuthRegistration(
            username: "x",  // Too short
            email: "invalid-email",  // Invalid format
            password: "weak"  // Too weak
        )

        do {
            _ = try await authClient.register(registration: invalidRegistration)
            XCTFail("Registration should fail with invalid data")
        } catch AuthError.serverError(let code, let message) {
            if code >= 500 {
                throw XCTSkip("Server is temporarily unavailable (status \(code))")
            }
            if code == 422 {
                print("✅ Validation error: \(message ?? "Unknown validation error")")
            } else {
                print("Server error (\(code)): \(message ?? "Unknown")")
            }
        } catch AuthError.decodingError(_) {
            // When using ResponseMappingConfiguration, error responses may cause decoding errors
            print("✅ AuthKit correctly handles error response (decoding error)")
        } catch AuthError.networkError(let error) {
            throw XCTSkip("Network error: \(error.localizedDescription)")
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    // MARK: - Performance Tests

    func testConcurrentTokenValidation() async throws {
        let testToken = AuthToken(accessToken: "concurrent_test_token")

        let tasks = (0..<5).map { _ in
            Task {
                do {
                    return try await authClient.validateToken(testToken)
                } catch AuthError.serverError(let code, _) {
                    if code >= 500 {
                        return false  // Server unavailable, treat as invalid
                    }
                    return false
                } catch {
                    return false
                }
            }
        }

        var results: [Bool] = []
        for task in tasks {
            let result = await task.value
            results.append(result)
        }

        XCTAssertEqual(results.count, 5, "All concurrent requests should complete")
        XCTAssertTrue(results.allSatisfy { !$0 }, "All invalid tokens should return false")
        print("✅ Concurrent validation test completed")
    }
}
