import AuthKit
import Foundation

/// Configuration for the test server at auth.reidchatham.com
enum TestServerConfiguration {
    /// Base URL for the test server
    static var baseURL: URL {
        URL(string: "https://auth.reidchatham.com/api")!
    }

    /// Endpoints compatible with the test server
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

    /// Response mapping for the test server format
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

    /// Create an AuthConfig for the test server
    static func config(baseURL: URL? = nil) throws -> AuthConfig {
        try AuthConfig(
            baseURL: baseURL ?? self.baseURL,
            endpoints: endpoints,
            responseMapping: responseMapping
        )
    }
}
