import Foundation
@testable import AuthKit

/// Configuration for the test server at auth.reidchatham.com
/// This replaces the former built-in .rubyServer configuration
enum TestServerConfiguration {
    /// Base URL for the test authentication server
    static var baseURL: URL {
        URL(string: "https://auth.reidchatham.com/api")!
    }

    /// Endpoint configuration for the test server
    static var endpoints: AuthEndpoints {
        AuthEndpoints(
            login: "/login",
            register: "/register",
            refresh: "/refresh",
            logout: "/logout",
            validate: "/verify",
            profile: "/profile",
            adminUsers: "/admin/users",
            verifyEmail: "/verify_email",
            resendVerification: "/resend_verification",
            forgotPassword: "/forgot_password",
            resetPassword: "/reset_password",
            changePassword: "/change_password"
        )
    }

    /// Response mapping for the test server's custom format
    /// The test server returns tokens in a non-OAuth format:
    /// - Login: {"token": "...", "user_id": 123}
    /// - Refresh: {"token": "...", "refresh_token": "..."}
    static var responseMapping: ResponseMappingConfiguration {
        ResponseMappingConfiguration(
            login: LoginResponseMapping(
                tokenPath: "token",
                refreshTokenPath: "refresh_token",
                userIdPath: "user_id"
            ),
            tokenRefresh: TokenRefreshMapping(
                tokenPath: "token",
                refreshTokenPath: "refresh_token"
            )
        )
    }

    /// Create a complete AuthConfig for the test server
    /// - Parameter baseURL: Optional override for the base URL (useful for localhost testing)
    /// - Returns: A configured AuthConfig for the test server
    static func config(baseURL: URL? = nil) throws -> AuthConfig {
        try AuthConfig(
            baseURL: baseURL ?? self.baseURL,
            endpoints: endpoints,
            responseMapping: responseMapping
        )
    }
}
