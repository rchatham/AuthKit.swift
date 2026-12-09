import XCTest
@testable import AuthKit

final class EmailVerificationAndPasswordTests: XCTestCase {
    var mockNetworkClient: EnhancedMockNetworkClient!
    var authClient: AuthClient!
    var config: AuthConfig!

    override func setUp() {
        super.setUp()
        mockNetworkClient = EnhancedMockNetworkClient()
        config = try! AuthConfig(
            baseURL: URL(string: "https://api.example.com")!,
            endpoints: TestServerConfiguration.endpoints
        )
        authClient = AuthClient(config: config, networkClient: mockNetworkClient)
    }

    override func tearDown() {
        mockNetworkClient = nil
        authClient = nil
        config = nil
        super.tearDown()
    }

    // MARK: - Email Verification Tests

    func testVerifyEmail() async throws {
        let verificationToken = "test-verification-token"

        mockNetworkClient.verifyEmailResponse = VerifyEmailResponse(
            success: true,
            message: "Email verified successfully",
            token: nil,
            userId: 123
        )

        let response = try await authClient.verifyEmail(token: verificationToken)

        XCTAssertTrue(response.success)
        XCTAssertEqual(response.message, "Email verified successfully")
        XCTAssertNil(response.token)
        XCTAssertEqual(response.userId, 123)
        XCTAssertEqual(mockNetworkClient.lastRequestURL?.path, "/verify_email")
    }

    func testVerifyEmailWithAutoLogin() async throws {
        let verificationToken = "test-verification-token"

        mockNetworkClient.verifyEmailResponse = VerifyEmailResponse(
            success: true,
            message: "Email verified successfully",
            token: "auto-login-token",
            userId: 123
        )

        let response = try await authClient.verifyEmail(token: verificationToken)

        XCTAssertTrue(response.success)
        XCTAssertEqual(response.token, "auto-login-token")
        XCTAssertEqual(response.userId, 123)
    }

    func testResendVerificationEmail() async throws {
        let email = "test@example.com"

        mockNetworkClient.resendVerificationResponse = ResendVerificationResponse(
            success: true,
            message: "Verification email sent"
        )

        let response = try await authClient.resendVerificationEmail(email: email)

        XCTAssertTrue(response.success)
        XCTAssertEqual(response.message, "Verification email sent")
        XCTAssertEqual(mockNetworkClient.lastRequestURL?.path, "/resend_verification")
    }

    func testVerifyEmailWithMissingEndpoint() async throws {
        let configWithoutEndpoint = try AuthConfig(
            baseURL: URL(string: "https://api.example.com")!,
            endpoints: AuthEndpoints(
                login: "/login",
                register: "/register",
                refresh: "/refresh",
                logout: "/logout",
                validate: "/verify"
            )
        )
        let clientWithoutEndpoint = AuthClient(
            config: configWithoutEndpoint,
            networkClient: mockNetworkClient
        )

        do {
            _ = try await clientWithoutEndpoint.verifyEmail(token: "test")
            XCTFail("Expected configuration error")
        } catch AuthError.configurationError(let message) {
            XCTAssertTrue(message.contains("Email verification"))
        } catch {
            XCTFail("Expected AuthError.configurationError, got: \(error)")
        }
    }

    // MARK: - Password Management Tests

    func testForgotPassword() async throws {
        let email = "test@example.com"

        mockNetworkClient.forgotPasswordResponse = ForgotPasswordResponse(
            success: true,
            message: "Password reset email sent"
        )

        let response = try await authClient.forgotPassword(email: email)

        XCTAssertTrue(response.success)
        XCTAssertEqual(response.message, "Password reset email sent")
        XCTAssertEqual(mockNetworkClient.lastRequestURL?.path, "/forgot_password")
    }

    func testResetPassword() async throws {
        let resetToken = "reset-token-123"
        let newPassword = "newSecurePassword123"

        mockNetworkClient.resetPasswordResponse = ResetPasswordResponse(
            success: true,
            message: "Password reset successfully"
        )

        let response = try await authClient.resetPassword(token: resetToken, newPassword: newPassword)

        XCTAssertTrue(response.success)
        XCTAssertEqual(response.message, "Password reset successfully")
        XCTAssertEqual(mockNetworkClient.lastRequestURL?.path, "/reset_password")

        // Verify request body contains the correct data
        if let body = mockNetworkClient.lastBody {
            let request = try JSONDecoder().decode(ResetPasswordRequest.self, from: body)
            XCTAssertEqual(request.token, resetToken)
            XCTAssertEqual(request.newPassword, newPassword)
        } else {
            XCTFail("Request body should not be nil")
        }
    }

    func testChangePassword() async throws {
        let token = AuthToken(
            accessToken: "test-token",
            refreshToken: nil,
            tokenType: "Bearer"
        )
        let currentPassword = "oldPassword123"
        let newPassword = "newPassword456"

        mockNetworkClient.changePasswordResponse = ChangePasswordResponse(
            success: true,
            message: "Password changed successfully"
        )

        let response = try await authClient.changePassword(
            token: token,
            currentPassword: currentPassword,
            newPassword: newPassword
        )

        XCTAssertTrue(response.success)
        XCTAssertEqual(response.message, "Password changed successfully")
        XCTAssertEqual(mockNetworkClient.lastRequestURL?.path, "/change_password")

        // Verify authorization header is present
        XCTAssertEqual(mockNetworkClient.lastHeaders?["Authorization"], "Bearer test-token")

        // Verify request body
        if let body = mockNetworkClient.lastBody {
            let request = try JSONDecoder().decode(ChangePasswordRequest.self, from: body)
            XCTAssertEqual(request.currentPassword, currentPassword)
            XCTAssertEqual(request.newPassword, newPassword)
        } else {
            XCTFail("Request body should not be nil")
        }
    }

    func testChangePasswordWithMissingEndpoint() async throws {
        let configWithoutEndpoint = try AuthConfig(
            baseURL: URL(string: "https://api.example.com")!,
            endpoints: AuthEndpoints(
                login: "/login",
                register: "/register",
                refresh: "/refresh",
                logout: "/logout",
                validate: "/verify"
            )
        )
        let clientWithoutEndpoint = AuthClient(
            config: configWithoutEndpoint,
            networkClient: mockNetworkClient
        )

        let token = AuthToken(accessToken: "test", refreshToken: nil)

        do {
            _ = try await clientWithoutEndpoint.changePassword(
                token: token,
                currentPassword: "old",
                newPassword: "new"
            )
            XCTFail("Expected configuration error")
        } catch AuthError.configurationError(let message) {
            XCTAssertTrue(message.contains("Change password"))
        } catch {
            XCTFail("Expected AuthError.configurationError, got: \(error)")
        }
    }
}

// MARK: - Enhanced Mock Network Client

class EnhancedMockNetworkClient: NetworkClient {
    // Existing responses
    var standardTokenResponse: TokenResponseData?
    var validationResponse: ValidationResponseData?
    var userProfileResponse: UserProfile?
    var userListResponse: UserListResponseData?

    // New responses for email verification and password management
    var verifyEmailResponse: VerifyEmailResponse?
    var resendVerificationResponse: ResendVerificationResponse?
    var forgotPasswordResponse: ForgotPasswordResponse?
    var resetPasswordResponse: ResetPasswordResponse?
    var changePasswordResponse: ChangePasswordResponse?

    var shouldFailFirst = false
    var shouldFailSecond = false
    var failureError: Error = AuthError.networkError(NSError(domain: "test", code: 0))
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

        if requestCount == 1 && shouldFailFirst {
            throw failureError
        }

        if requestCount == 2 && shouldFailSecond {
            throw failureError
        }

        let responseTypeName = String(describing: T.self)

        // Email verification responses
        if responseTypeName.contains("VerifyEmailResponse"), let response = verifyEmailResponse {
            let data = try JSONEncoder().encode(response)
            return try JSONDecoder().decode(T.self, from: data)
        }

        if responseTypeName.contains("ResendVerificationResponse"), let response = resendVerificationResponse {
            let data = try JSONEncoder().encode(response)
            return try JSONDecoder().decode(T.self, from: data)
        }

        // Password management responses
        if responseTypeName.contains("ForgotPasswordResponse"), let response = forgotPasswordResponse {
            let data = try JSONEncoder().encode(response)
            return try JSONDecoder().decode(T.self, from: data)
        }

        if responseTypeName.contains("ResetPasswordResponse"), let response = resetPasswordResponse {
            let data = try JSONEncoder().encode(response)
            return try JSONDecoder().decode(T.self, from: data)
        }

        if responseTypeName.contains("ChangePasswordResponse"), let response = changePasswordResponse {
            let data = try JSONEncoder().encode(response)
            return try JSONDecoder().decode(T.self, from: data)
        }

        // Existing responses
        if T.self == JSONValue.self || responseTypeName.contains("TokenResponse"),
           let response = standardTokenResponse {
            let data = try JSONEncoder().encode(response)
            return try JSONDecoder().decode(T.self, from: data)
        }

        if responseTypeName.contains("ValidationResponse") {
            let data = try validationResponse.map { try JSONEncoder().encode($0) } ?? Data("{}".utf8)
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
