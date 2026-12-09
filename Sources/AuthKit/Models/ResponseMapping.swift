import Foundation

// MARK: - Response Mapping Configuration

/// Configuration for mapping API responses to AuthKit models
///
/// This allows AuthKit to work with any API response structure by specifying
/// paths to extract values from responses. Supports nested paths using dot notation.
///
/// Example:
/// ```swift
/// let mapping = ResponseMappingConfiguration(
///     login: LoginResponseMapping(
///         tokenPath: "data.access_token",
///         userIdPath: "data.user.id"
///     )
/// )
/// ```
@available(iOS 13.0, macOS 10.15, *)
public struct ResponseMappingConfiguration: Equatable, Sendable {
    /// Mapping for login/register response
    public let login: LoginResponseMapping?

    /// Mapping for token refresh response
    public let tokenRefresh: TokenRefreshMapping?

    /// Mapping for user profile response
    public let userProfile: UserProfileMapping?

    /// Format for the Authorization header (default: "Bearer {token}")
    /// Use {token} as placeholder for the actual token value
    public let authHeaderFormat: String

    public init(
        login: LoginResponseMapping? = nil,
        tokenRefresh: TokenRefreshMapping? = nil,
        userProfile: UserProfileMapping? = nil,
        authHeaderFormat: String = "Bearer {token}"
    ) {
        self.login = login
        self.tokenRefresh = tokenRefresh
        self.userProfile = userProfile
        self.authHeaderFormat = authHeaderFormat
    }
}

// MARK: - Login Response Mapping

/// Maps paths in login/register API responses to AuthKit's AuthToken model
///
/// Supports nested paths using dot notation (e.g., "data.user.token")
///
/// Example API response:
/// ```json
/// {
///   "data": {
///     "jwt_token": "abc123",
///     "refresh": "xyz789",
///     "user": {
///       "id": 42,
///       "email": "user@example.com"
///     }
///   },
///   "meta": {
///     "message": "Login successful"
///   }
/// }
/// ```
///
/// Mapping configuration:
/// ```swift
/// LoginResponseMapping(
///     tokenPath: "data.jwt_token",
///     refreshTokenPath: "data.refresh",
///     userIdPath: "data.user.id",
///     userEmailPath: "data.user.email",
///     messagePath: "meta.message"
/// )
/// ```
@available(iOS 13.0, macOS 10.15, *)
public struct LoginResponseMapping: Equatable, Sendable {
    /// Path to access token (e.g., "access_token" or "data.token")
    public let tokenPath: String

    /// Path to refresh token (optional, e.g., "refresh_token" or "data.refresh")
    public let refreshTokenPath: String?

    /// Path to token type (optional, defaults to "Bearer" if not provided)
    public let tokenTypePath: String?

    /// Path to token expiration in seconds (optional, e.g., "expires_in")
    public let expiresInPath: String?

    /// Path to user ID (optional, e.g., "user_id" or "data.user.id")
    public let userIdPath: String?

    /// Path to user email (optional)
    public let userEmailPath: String?

    /// Path to full user object (optional, e.g., "user" or "data.user")
    public let userObjectPath: String?

    /// Path to success/error message (optional)
    public let messagePath: String?

    /// Path to the granted scope, if the API returns one
    public let scopePath: String?

    /// Paths tried, in order, when ``tokenPath`` holds no token
    public let tokenFallbackPaths: [String]

    /// Paths tried, in order, after ``refreshTokenPath``
    public let refreshTokenFallbackPaths: [String]

    /// Paths tried, in order, after ``tokenTypePath``
    public let tokenTypeFallbackPaths: [String]

    /// Paths tried, in order, after ``expiresInPath``
    public let expiresInFallbackPaths: [String]

    /// Paths tried, in order, after ``userIdPath``
    public let userIdFallbackPaths: [String]

    public init(
        tokenPath: String,
        refreshTokenPath: String? = nil,
        tokenTypePath: String? = nil,
        expiresInPath: String? = nil,
        userIdPath: String? = nil,
        userEmailPath: String? = nil,
        userObjectPath: String? = nil,
        messagePath: String? = nil,
        scopePath: String? = nil,
        tokenFallbackPaths: [String] = [],
        refreshTokenFallbackPaths: [String] = [],
        tokenTypeFallbackPaths: [String] = [],
        expiresInFallbackPaths: [String] = [],
        userIdFallbackPaths: [String] = []
    ) {
        self.tokenPath = tokenPath
        self.refreshTokenPath = refreshTokenPath
        self.tokenTypePath = tokenTypePath
        self.expiresInPath = expiresInPath
        self.userIdPath = userIdPath
        self.userEmailPath = userEmailPath
        self.userObjectPath = userObjectPath
        self.messagePath = messagePath
        self.scopePath = scopePath
        self.tokenFallbackPaths = tokenFallbackPaths
        self.refreshTokenFallbackPaths = refreshTokenFallbackPaths
        self.tokenTypeFallbackPaths = tokenTypeFallbackPaths
        self.expiresInFallbackPaths = expiresInFallbackPaths
        self.userIdFallbackPaths = userIdFallbackPaths
    }

    /// Accepts the common spellings of every token field.
    ///
    /// The access token is read from `access_token`, then `accessToken`, then
    /// `token`; the other fields accept snake case or camel case, and the user
    /// id may also be `uid`. `AuthClient` uses this when no login mapping is
    /// configured.
    public static let tolerant = LoginResponseMapping(
        tokenPath: "access_token",
        refreshTokenPath: "refresh_token",
        tokenTypePath: "token_type",
        expiresInPath: "expires_in",
        userIdPath: "user_id",
        scopePath: "scope",
        tokenFallbackPaths: ["accessToken", "token"],
        refreshTokenFallbackPaths: ["refreshToken"],
        tokenTypeFallbackPaths: ["tokenType"],
        expiresInFallbackPaths: ["expiresIn"],
        userIdFallbackPaths: ["userId", "uid"]
    )
}

// MARK: - Token Refresh Response Mapping

/// Maps paths in token refresh API responses
@available(iOS 13.0, macOS 10.15, *)
public struct TokenRefreshMapping: Equatable, Sendable {
    /// Path to new access token
    public let tokenPath: String

    /// Path to new refresh token (optional)
    public let refreshTokenPath: String?

    /// Path to token type (optional)
    public let tokenTypePath: String?

    /// Path to token expiration (optional)
    public let expiresInPath: String?

    /// Path to the granted scope, if the API returns one
    public let scopePath: String?

    /// Paths tried, in order, when ``tokenPath`` holds no token
    public let tokenFallbackPaths: [String]

    /// Paths tried, in order, after ``refreshTokenPath``
    public let refreshTokenFallbackPaths: [String]

    /// Paths tried, in order, after ``tokenTypePath``
    public let tokenTypeFallbackPaths: [String]

    /// Paths tried, in order, after ``expiresInPath``
    public let expiresInFallbackPaths: [String]

    public init(
        tokenPath: String,
        refreshTokenPath: String? = nil,
        tokenTypePath: String? = nil,
        expiresInPath: String? = nil,
        scopePath: String? = nil,
        tokenFallbackPaths: [String] = [],
        refreshTokenFallbackPaths: [String] = [],
        tokenTypeFallbackPaths: [String] = [],
        expiresInFallbackPaths: [String] = []
    ) {
        self.tokenPath = tokenPath
        self.refreshTokenPath = refreshTokenPath
        self.tokenTypePath = tokenTypePath
        self.expiresInPath = expiresInPath
        self.scopePath = scopePath
        self.tokenFallbackPaths = tokenFallbackPaths
        self.refreshTokenFallbackPaths = refreshTokenFallbackPaths
        self.tokenTypeFallbackPaths = tokenTypeFallbackPaths
        self.expiresInFallbackPaths = expiresInFallbackPaths
    }

    /// Accepts the common spellings of every token field.
    ///
    /// The access token is read from `access_token`, then `accessToken`, then
    /// `token`; the other fields accept snake case or camel case. `AuthClient`
    /// uses this when no refresh mapping is configured.
    public static let tolerant = TokenRefreshMapping(
        tokenPath: "access_token",
        refreshTokenPath: "refresh_token",
        tokenTypePath: "token_type",
        expiresInPath: "expires_in",
        scopePath: "scope",
        tokenFallbackPaths: ["accessToken", "token"],
        refreshTokenFallbackPaths: ["refreshToken"],
        tokenTypeFallbackPaths: ["tokenType"],
        expiresInFallbackPaths: ["expiresIn"]
    )
}

// MARK: - User Profile Response Mapping

/// Maps paths in user profile API responses
@available(iOS 13.0, macOS 10.15, *)
public struct UserProfileMapping: Equatable, Sendable {
    /// Path to user ID
    public let userIdPath: String

    /// Path to user email
    public let emailPath: String

    /// Path to username (optional)
    public let usernamePath: String?

    /// Path to full user object (optional)
    public let userObjectPath: String?

    /// Path to admin flag (optional)
    public let isAdminPath: String?

    public init(
        userIdPath: String,
        emailPath: String,
        usernamePath: String? = nil,
        userObjectPath: String? = nil,
        isAdminPath: String? = nil
    ) {
        self.userIdPath = userIdPath
        self.emailPath = emailPath
        self.usernamePath = usernamePath
        self.userObjectPath = userObjectPath
        self.isAdminPath = isAdminPath
    }
}

// MARK: - Predefined Mapping Configurations

@available(iOS 13.0, macOS 10.15, *)
extension ResponseMappingConfiguration {
    /// Standard OAuth 2.0 response mapping
    public static let standardOAuth = ResponseMappingConfiguration(
        login: LoginResponseMapping(
            tokenPath: "access_token",
            refreshTokenPath: "refresh_token",
            tokenTypePath: "token_type",
            expiresInPath: "expires_in"
        ),
        tokenRefresh: TokenRefreshMapping(
            tokenPath: "access_token",
            refreshTokenPath: "refresh_token",
            tokenTypePath: "token_type",
            expiresInPath: "expires_in"
        ),
        authHeaderFormat: "Bearer {token}"
    )

    /// Nested data structure (common in modern APIs)
    /// Example: { "data": { "token": "...", "user": { "id": 1 } } }
    public static let nestedData = ResponseMappingConfiguration(
        login: LoginResponseMapping(
            tokenPath: "data.token",
            refreshTokenPath: "data.refresh_token",
            userIdPath: "data.user.id",
            userEmailPath: "data.user.email",
            userObjectPath: "data.user"
        ),
        tokenRefresh: TokenRefreshMapping(
            tokenPath: "data.token",
            refreshTokenPath: "data.refresh_token"
        ),
        userProfile: UserProfileMapping(
            userIdPath: "data.id",
            emailPath: "data.email",
            usernamePath: "data.username",
            userObjectPath: "data"
        ),
        authHeaderFormat: "Bearer {token}"
    )
}
