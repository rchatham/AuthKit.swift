import Vapor

/// Registers the server discovery endpoint for client SDK auto-configuration.
///
/// Endpoint:
/// - `GET /.well-known/authkit-configuration` - Returns server configuration
///
/// This follows the well-known URI pattern (RFC 8615) for service discovery.
/// Clients can fetch this endpoint to automatically configure themselves.
func registerDiscoveryRoutes(_ app: Application) throws {
    // Discovery endpoint - public, cacheable
    app.get(".well-known", "authkit-configuration") { req async -> DiscoveryResponse in
        return DiscoveryResponse(
            version: "1.0",
            serverVersion: AppVersion.current,
            endpoints: .init(
                login: "/auth/login",
                register: "/auth/register",
                refresh: "/auth/refresh",
                logout: "/logout",
                profile: "/profile",
                verifyEmail: "/auth/verify-email",
                forgotPassword: "/auth/forgot-password",
                resetPassword: "/auth/reset-password",
                changePassword: "/change-password",
                health: "/health",
                metrics: "/metrics"
            ),
            responseFormat: "standard_oauth",
            features: .init(
                emailVerification: req.application.isEmailServiceConfigured,
                passwordReset: req.application.isEmailServiceConfigured,
                refreshTokens: true,
                refreshTokenRotation: Environment.get("ROTATE_REFRESH_TOKENS") == "true",
                accountLockout: true,
                rateLimiting: true,
                tokenBlacklist: req.application.isRedisRateLimitingEnabled,
                adminAPI: true
            ),
            rateLimits: .init(
                login: .init(maxAttempts: 5, windowSeconds: 60),
                register: .init(maxAttempts: 5, windowSeconds: 60),
                forgotPassword: .init(maxAttempts: 5, windowSeconds: 60)
            ),
            security: .init(
                passwordMinLength: 8,
                accountLockoutThreshold: 5,
                accountLockoutDurationMinutes: 15,
                accessTokenLifetimeSeconds: 900,
                refreshTokenLifetimeDays: 7
            ),
            documentation: req.application.environment != .production || Environment.get("ENABLE_DOCS") == "true"
                ? "/docs"
                : nil
        )
    }

    app.logger.info("[VaporServer] Server discovery endpoint enabled at /.well-known/authkit-configuration")
}

// MARK: - Response Models

struct DiscoveryResponse: Content {
    /// Discovery document version
    let version: String

    /// Server version
    let serverVersion: String

    /// Available API endpoints
    let endpoints: Endpoints

    /// Response format hint for clients
    let responseFormat: String

    /// Available features
    let features: Features

    /// Rate limiting configuration
    let rateLimits: RateLimits

    /// Security configuration
    let security: Security

    /// Documentation URL (if enabled)
    let documentation: String?

    struct Endpoints: Content {
        let login: String
        let register: String
        let refresh: String
        let logout: String
        let profile: String
        let verifyEmail: String
        let forgotPassword: String
        let resetPassword: String
        let changePassword: String
        let health: String
        let metrics: String
    }

    struct Features: Content {
        let emailVerification: Bool
        let passwordReset: Bool
        let refreshTokens: Bool
        let refreshTokenRotation: Bool
        let accountLockout: Bool
        let rateLimiting: Bool
        let tokenBlacklist: Bool
        let adminAPI: Bool
    }

    struct RateLimits: Content {
        let login: RateLimit
        let register: RateLimit
        let forgotPassword: RateLimit

        struct RateLimit: Content {
            let maxAttempts: Int
            let windowSeconds: Int
        }
    }

    struct Security: Content {
        let passwordMinLength: Int
        let accountLockoutThreshold: Int
        let accountLockoutDurationMinutes: Int
        let accessTokenLifetimeSeconds: Int
        let refreshTokenLifetimeDays: Int
    }
}
