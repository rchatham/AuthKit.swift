import Foundation

// MARK: - Server Discovery

/// Automatically discovers and configures AuthKit client settings from a server.
///
/// Uses the well-known discovery endpoint to fetch server configuration:
/// ```swift
/// let config = try await ServerDiscovery.discover(from: serverURL)
/// let client = AuthClient(config: config)
/// ```
///
/// This enables clients to auto-configure themselves without hardcoding endpoint paths
/// or worrying about server feature availability.
public enum ServerDiscovery {

    /// Discovers server configuration from the well-known endpoint.
    ///
    /// - Parameter serverURL: Base URL of the AuthKit server (e.g., "https://api.example.com")
    /// - Returns: An `AuthConfig` configured for the discovered server
    /// - Throws: `DiscoveryError` if discovery fails
    @available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
    public static func discover(from serverURL: URL) async throws -> AuthConfig {
        let discoveryURL = serverURL.appendingPathComponent(".well-known/authkit-configuration")

        let (data, response) = try await URLSession.shared.data(from: discoveryURL)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw DiscoveryError.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            throw DiscoveryError.serverError(statusCode: httpResponse.statusCode)
        }

        let discovery: ServerDiscoveryResponse
        do {
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            discovery = try decoder.decode(ServerDiscoveryResponse.self, from: data)
        } catch {
            throw DiscoveryError.invalidFormat(error)
        }

        // Build AuthConfig from discovery response
        return try AuthConfig(
            baseURL: serverURL,
            endpoints: AuthEndpoints(
                login: discovery.endpoints.login,
                register: discovery.endpoints.register,
                refresh: discovery.endpoints.refresh,
                logout: discovery.endpoints.logout,
                profile: discovery.endpoints.profile,
                forgotPassword: discovery.endpoints.forgotPassword,
                resetPassword: discovery.endpoints.resetPassword
            )
        )
    }

    /// Checks if a server supports AuthKit discovery.
    ///
    /// - Parameter serverURL: Base URL to check
    /// - Returns: `true` if the server responds to the discovery endpoint
    @available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
    public static func isSupported(at serverURL: URL) async -> Bool {
        let discoveryURL = serverURL.appendingPathComponent(".well-known/authkit-configuration")

        do {
            let (_, response) = try await URLSession.shared.data(from: discoveryURL)
            return (response as? HTTPURLResponse)?.statusCode == 200
        } catch {
            return false
        }
    }

    /// Fetches full server capabilities.
    ///
    /// - Parameter serverURL: Base URL of the AuthKit server
    /// - Returns: Complete server capabilities and configuration
    /// - Throws: `DiscoveryError` if discovery fails
    @available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
    public static func fetchCapabilities(from serverURL: URL) async throws -> ServerCapabilities {
        let discoveryURL = serverURL.appendingPathComponent(".well-known/authkit-configuration")

        let (data, response) = try await URLSession.shared.data(from: discoveryURL)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw DiscoveryError.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            throw DiscoveryError.serverError(statusCode: httpResponse.statusCode)
        }

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let discovery = try decoder.decode(ServerDiscoveryResponse.self, from: data)

        return ServerCapabilities(
            serverVersion: discovery.serverVersion,
            features: discovery.features,
            rateLimits: discovery.rateLimits,
            security: discovery.security,
            documentationURL: discovery.documentation.map { serverURL.appendingPathComponent($0) }
        )
    }
}

// MARK: - Discovery Errors

/// Errors that can occur during server discovery.
public enum DiscoveryError: Error, LocalizedError {
    case invalidResponse
    case serverError(statusCode: Int)
    case invalidFormat(Error)
    case networkError(Error)

    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Invalid response from server"
        case .serverError(let code):
            return "Server returned error status: \(code)"
        case .invalidFormat(let error):
            return "Invalid discovery document format: \(error.localizedDescription)"
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        }
    }
}

// MARK: - Discovery Response Models

/// Server discovery response from /.well-known/authkit-configuration
struct ServerDiscoveryResponse: Decodable {
    let version: String
    let serverVersion: String
    let endpoints: Endpoints
    let responseFormat: String
    let features: Features
    let rateLimits: RateLimits
    let security: Security
    let documentation: String?

    struct Endpoints: Decodable {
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

    struct Features: Decodable {
        let emailVerification: Bool
        let passwordReset: Bool
        let refreshTokens: Bool
        let refreshTokenRotation: Bool
        let accountLockout: Bool
        let rateLimiting: Bool
        let tokenBlacklist: Bool
        let adminAPI: Bool
    }

    struct RateLimits: Decodable {
        let login: RateLimit
        let register: RateLimit
        let forgotPassword: RateLimit

        struct RateLimit: Decodable {
            let maxAttempts: Int
            let windowSeconds: Int
        }
    }

    struct Security: Decodable {
        let passwordMinLength: Int
        let accountLockoutThreshold: Int
        let accountLockoutDurationMinutes: Int
        let accessTokenLifetimeSeconds: Int
        let refreshTokenLifetimeDays: Int
    }
}

// MARK: - Public Capability Models

/// Server capabilities and configuration details.
public struct ServerCapabilities {
    /// Server version string
    public let serverVersion: String

    /// Available features
    public let features: FeatureFlags

    /// Rate limiting configuration
    public let rateLimits: RateLimitConfig

    /// Security configuration
    public let security: SecurityConfig

    /// URL to API documentation (if enabled)
    public let documentationURL: URL?

    /// Feature availability flags
    public struct FeatureFlags {
        public let emailVerification: Bool
        public let passwordReset: Bool
        public let refreshTokens: Bool
        public let refreshTokenRotation: Bool
        public let accountLockout: Bool
        public let rateLimiting: Bool
        public let tokenBlacklist: Bool
        public let adminAPI: Bool
    }

    /// Rate limiting configuration
    public struct RateLimitConfig {
        public let login: Limit
        public let register: Limit
        public let forgotPassword: Limit

        public struct Limit {
            public let maxAttempts: Int
            public let windowSeconds: Int
        }
    }

    /// Security policy configuration
    public struct SecurityConfig {
        public let passwordMinLength: Int
        public let accountLockoutThreshold: Int
        public let accountLockoutDurationMinutes: Int
        public let accessTokenLifetimeSeconds: Int
        public let refreshTokenLifetimeDays: Int
    }

    init(serverVersion: String, features: ServerDiscoveryResponse.Features,
         rateLimits: ServerDiscoveryResponse.RateLimits,
         security: ServerDiscoveryResponse.Security,
         documentationURL: URL?) {
        self.serverVersion = serverVersion
        self.features = FeatureFlags(
            emailVerification: features.emailVerification,
            passwordReset: features.passwordReset,
            refreshTokens: features.refreshTokens,
            refreshTokenRotation: features.refreshTokenRotation,
            accountLockout: features.accountLockout,
            rateLimiting: features.rateLimiting,
            tokenBlacklist: features.tokenBlacklist,
            adminAPI: features.adminAPI
        )
        self.rateLimits = RateLimitConfig(
            login: .init(maxAttempts: rateLimits.login.maxAttempts, windowSeconds: rateLimits.login.windowSeconds),
            register: .init(maxAttempts: rateLimits.register.maxAttempts, windowSeconds: rateLimits.register.windowSeconds),
            forgotPassword: .init(maxAttempts: rateLimits.forgotPassword.maxAttempts, windowSeconds: rateLimits.forgotPassword.windowSeconds)
        )
        self.security = SecurityConfig(
            passwordMinLength: security.passwordMinLength,
            accountLockoutThreshold: security.accountLockoutThreshold,
            accountLockoutDurationMinutes: security.accountLockoutDurationMinutes,
            accessTokenLifetimeSeconds: security.accessTokenLifetimeSeconds,
            refreshTokenLifetimeDays: security.refreshTokenLifetimeDays
        )
        self.documentationURL = documentationURL
    }
}
