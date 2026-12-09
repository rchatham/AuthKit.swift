# AuthKit API Reference

Complete API documentation for AuthKit.swift authentication library.

## Table of Contents

- [Added in 0.2.0](#added-in-020)
- [Core Protocols](#core-protocols)
- [Main Classes](#main-classes)
- [Data Models](#data-models)
- [Error Types](#error-types)
- [SwiftUI Components](#swiftui-components)
- [Storage Protocols](#storage-protocols)
- [Network Abstractions](#network-abstractions)
- [JWT Utilities](#jwt-utilities)
- [Response Mapping](#response-mapping)
- [Convenience Request Methods](#convenience-request-methods)

## Added in 0.2.0

A summary of the 0.2.0 additions. Each type carries full documentation comments; [Upgrading to 0.2.0](../MIGRATION_GUIDE.md#upgrading-to-020) lists the behavior changes.

### SessionScopedAuthorizer

Authorizes requests against one session and recovers from a 401 without acting on any other session. See [Session-bound credentials](session-identity.md) for the decision table.

```swift
@MainActor public final class SessionScopedAuthorizer {
    public struct Options: Sendable { public var endsSessionOnFinalRejection: Bool }
    public init(authority: any AuthCredentialAuthority, options: Options = Options(),
                logger: any AuthLogger = SystemAuthLogger(),
                validateDispatch: @escaping @MainActor () throws -> Void = {})

    public func perform(_ request: URLRequest, replayGuard: AuthRequestReplayGuard = .init(),
                        transport: AuthRequestTransport) async throws -> (Data, HTTPURLResponse)
    public func execute<Value>(replayGuard: AuthRequestReplayGuard = .init(),
        attempt: @MainActor (AuthCredentialSnapshot) async throws -> AuthorizedAttemptResult<Value>
    ) async throws -> Value

    public func captureCredential() throws -> AuthCredentialSnapshot
    public func validateBeforeDispatch(_ credential: AuthCredentialSnapshot) throws
    public func recoverFromUnauthorized(rejected: AuthCredentialSnapshot, isRetry: Bool,
        replayGuard: AuthRequestReplayGuard) async throws -> AuthCredentialSnapshot
}
```

Errors: `noToken` (no settled session at dispatch), `tokenExpired` (the rejected session was ended), `unauthorized` (the 401 could not be attributed to the current session).

`AuthRequestReplayGuard.markNonReplayable()` stops a request from ever being retried or recovered once its output has escaped. `AuthCredentialAuthority` is the protocol the authorizer talks to; `AuthManager` conforms.

### AuthManager additions

```swift
public init(client: AuthClientProtocol, storage: TokenStorage,
            requestTransport: @escaping AuthRequestTransport, logger: any AuthLogger = SystemAuthLogger())
public convenience init(client: AuthClientProtocol, storage: TokenStorage, session: URLSession,
                        logger: any AuthLogger = SystemAuthLogger())
public let logger: any AuthLogger
@MainActor public func validCredential(forceServerValidation: Bool = false) async throws -> AuthCredentialSnapshot
```

`validCredential()` throws `noToken` when nobody is signed in and `tokenExpired` when the session did not survive validation.

### AuthUserProfile

```swift
public struct AuthUserProfile: Codable, Equatable, Sendable {
    public let id: AuthUserID?          // .uuid, .string or .integer
    public let email: String
    public let name: String?
    public let username: String?
    public let isAdmin: Bool
    public let isEmailVerified: Bool
    public let createdAt: Date?
    public var displayName: String? { get }
}
```

Fetched with `AuthClientProtocol.fetchUserProfile(token:)`. Decoding accepts camel or snake case, a UUID, string or integer id, and an ISO 8601 or Unix `createdAt`.

### Configuration

- `LoginResponseMapping` and `TokenRefreshMapping` take ordered `*FallbackPaths` and a `scopePath`. `.tolerant` is the default when no mapping is configured.
- `AuthConfig(requestBodies:)` takes an `AuthRequestBodyMapping`: `.authKit` (default), `.vaporServer` or `.rubyAuthServer`. `loginGrantType` and `refreshGrantType` add an OAuth 2.0 `grant_type` to the login and refresh bodies.
- `AuthEndpoints.vaporServer` holds the routes of the server in `Server/`; `AuthEndpoints.rubyAuthServer` holds those of the Ruby/Sinatra auth server.
- `AuthConfig(additionalHeaders:)` sends headers with every `AuthClient` request; a request's own headers take precedence.
- `AuthConfig.rubyAuthServer(baseURL:)` configures the Ruby/Sinatra auth server: `/oauth/token` password and refresh grants, `GET /verify`, `X-API-Version: 2`.

### Validation

`SignInValidation.canSubmit(email:password:)`, `RegistrationValidation.validate(name:email:password:policy:)`, `EmailValidator.isValid(_:)` and `CredentialPolicy` (`.vaporServer`: a name and an 8-character password).

### Logging

`AuthLogger` is the protocol; `SystemAuthLogger` (unified logging), `SilentAuthLogger` and `AuthKitTesting.RecordingAuthLogger` implement it. `AuthLogRedactor` redacts headers, URLs and JSON bodies.

### Clients, storage and sessions

- `AuthClientProtocol` requires only `login`, `register`, `refreshToken`, `logout` and `validateToken`; the other methods default to throwing `configurationError`.
- `UnavailableAuthClient(reason:)` fails every call except `logout`.
- `InMemoryTokenStorage` keeps the token in memory, counts calls and can inject failures.
- `URLSessionConfiguration.authKitIsolated()` and `URLSessionNetworkClient.isolated()` share no cache, cookies or credentials.

### AuthKitTesting

A separate library product for tests: `ScriptedAuthClient`, `RecordingNetworkClient` and `RecordingAuthLogger`.

### AuthKitServer

A product of the root package with no dependencies. `JWTSecretPolicy.standard.resolve(rawValue:environmentName:isDevelopment:)` rejects a missing, blank, placeholder or short JWT secret outside development.

---

## Core Protocols

### AuthClientProtocol

The main interface for authentication operations.

```swift
public protocol AuthClientProtocol {
    /// Authenticate a user with credentials
    /// - Parameter credentials: User login credentials
    /// - Returns: Authentication token on success
    /// - Throws: AuthError on failure
    func login(credentials: AuthCredentials) async throws -> AuthToken
    
    /// Register a new user account
    /// - Parameter registration: User registration data
    /// - Returns: Authentication token for new user
    /// - Throws: AuthError on failure
    func register(registration: AuthRegistration) async throws -> AuthToken
    
    /// Refresh an existing authentication token
    /// - Parameter token: Current authentication token
    /// - Returns: New authentication token
    /// - Throws: AuthError on failure
    func refreshToken(_ token: AuthToken) async throws -> AuthToken
    
    /// Log out a user and invalidate their token
    /// - Parameter token: Authentication token to invalidate
    /// - Throws: AuthError on failure
    func logout(token: AuthToken) async throws
    
    /// Validate if a token is still valid
    /// - Parameter token: Token to validate
    /// - Returns: true if valid, false otherwise
    /// - Throws: AuthError on network/server errors
    func validateToken(_ token: AuthToken) async throws -> Bool
    
    /// Get the current user's profile information
    /// - Parameter token: Valid authentication token
    /// - Returns: User profile data
    /// - Throws: AuthError on failure
    func getProfile(token: AuthToken) async throws -> UserProfile
    
    /// List all users (admin only)
    /// - Parameter token: Valid admin authentication token
    /// - Returns: Array of user profiles
    /// - Throws: AuthError on failure or insufficient permissions
    func listUsers(token: AuthToken) async throws -> [UserProfile]
}
```

### TokenStorage

Protocol for secure token persistence.

```swift
public protocol TokenStorage {
    /// Save an authentication token securely
    /// - Parameter token: Token to save
    /// - Throws: Storage errors
    func saveToken(_ token: AuthToken) async throws
    
    /// Load a previously saved token
    /// - Returns: Saved token or nil if none exists
    /// - Throws: Storage errors
    func loadToken() async throws -> AuthToken?
    
    /// Clear any saved token
    /// - Throws: Storage errors
    func clearToken() async throws
}
```

### NetworkClient

Protocol for network operations abstraction.

```swift
public protocol NetworkClient {
    /// Perform a network request
    /// - Parameters:
    ///   - url: Request URL
    ///   - method: HTTP method
    ///   - headers: Optional HTTP headers
    ///   - body: Optional request body data
    /// - Returns: Decoded response object
    /// - Throws: Network or decoding errors
    func request<T: Codable>(
        url: URL,
        method: HTTPMethod,
        headers: [String: String]?,
        body: Data?
    ) async throws -> T
}
```

## Main Classes

### AuthClient

The primary implementation of authentication operations.

```swift
public class AuthClient: AuthClientProtocol {
    /// Initialize with configuration and network client
    /// - Parameters:
    ///   - config: Authentication configuration
    ///   - networkClient: Network client implementation
    public init(config: AuthConfig, networkClient: NetworkClient = URLSessionNetworkClient())
    
    /// Convenience initializer with base URL
    /// - Parameters:
    ///   - baseURL: API base URL
    ///   - networkClient: Network client implementation
    public convenience init(baseURL: URL, networkClient: NetworkClient = URLSessionNetworkClient())
}
```

#### Key Features

- **Dual Format Support**: Automatically handles Ruby server and OAuth response formats
- **Error Handling**: Comprehensive error mapping and handling
- **Testing**: Dependency injection for easy unit testing
- **Thread Safety**: All operations are async/await compatible

### AuthManager

High-level authentication state management with Combine support.

```swift
@MainActor
public class AuthManager: ObservableObject {
    /// Current authentication state
    @Published public var authState: AuthState = .unauthenticated
    
    /// Current authentication token (if any)
    @Published public var currentToken: AuthToken?
    
    /// Current user profile (if authenticated)
    @Published public var userProfile: UserProfile?
    
    /// Initialize with client and storage
    /// - Parameters:
    ///   - client: Authentication client
    ///   - tokenStorage: Token storage implementation
    public init(
        client: AuthClientProtocol,
        tokenStorage: TokenStorage = KeychainTokenStorage()
    )
    
    /// Authenticate user and update state
    /// - Parameter credentials: Login credentials
    /// - Throws: AuthError on failure
    public func login(credentials: AuthCredentials) async throws
    
    /// Register new user and update state
    /// - Parameter registration: Registration data
    /// - Throws: AuthError on failure
    public func register(registration: AuthRegistration) async throws
    
    /// Log out current user and clear state
    /// - Throws: AuthError on failure
    public func logout() async throws
    
    /// Refresh token if needed
    /// - Throws: AuthError on failure
    public func refreshTokenIfNeeded() async throws
    
    /// Load saved authentication state on startup
    public func loadSavedAuth() async
}
```

#### State Management

The `AuthManager` automatically handles:
- Token persistence across app launches
- Automatic token refresh when needed
- Profile loading after authentication
- State synchronization across the app

### KeychainTokenStorage

Secure token storage using iOS/macOS Keychain.

```swift
public class KeychainTokenStorage: TokenStorage {
    /// Initialize with service identifier
    /// - Parameter service: Keychain service identifier
    public init(service: String = "AuthKit")
    
    /// Save token to keychain
    public func saveToken(_ token: AuthToken) async throws
    
    /// Load token from keychain
    public func loadToken() async throws -> AuthToken?
    
    /// Clear token from keychain
    public func clearToken() async throws
}
```

### URLSessionNetworkClient

Default network client implementation using URLSession.

```swift
public class URLSessionNetworkClient: NetworkClient {
    /// Initialize with URLSession
    /// - Parameter session: URLSession instance
    public init(session: URLSession = .shared)
    
    /// Perform network request with automatic error handling
    public func request<T: Codable>(
        url: URL,
        method: HTTPMethod,
        headers: [String: String]?,
        body: Data?
    ) async throws -> T
}
```

#### Features

- Automatic JSON encoding/decoding
- HTTP status code handling
- Error mapping to AuthError types
- Content-Type header management

## Data Models

### AuthConfig

Configuration for authentication endpoints and settings.

```swift
public struct AuthConfig {
    /// Base URL for the authentication API
    public let baseURL: URL
    
    /// Endpoint configuration
    public let endpoints: AuthEndpoints
    
    /// Initialize with base URL and endpoints
    /// - Parameters:
    ///   - baseURL: API base URL
    ///   - endpoints: Endpoint configuration
    public init(baseURL: URL, endpoints: AuthEndpoints = .default)
}
```

### AuthEndpoints

Endpoint path configuration.

```swift
public struct AuthEndpoints {
    public let login: String
    public let register: String
    public let refresh: String
    public let logout: String
    public let validate: String
    public let profile: String?
    public let adminUsers: String?
    
    /// Default OAuth-style endpoints
    public static let `default`: AuthEndpoints
    
    /// Ruby server endpoints
    public static let rubyServer: AuthEndpoints
}
```

#### Predefined Configurations

**Default (OAuth-style)**:
- Login: `/auth/login`
- Register: `/auth/register`
- Refresh: `/auth/refresh`
- Logout: `/auth/logout`
- Validate: `/auth/validate`

**Ruby Server**:
- Login: `/login`
- Register: `/register`
- Refresh: `/refresh`
- Logout: `/logout`
- Validate: `/verify`
- Profile: `/profile`
- Admin Users: `/admin/users`

### AuthToken

Authentication token container.

```swift
public struct AuthToken: Codable, Equatable {
    /// JWT access token
    public let accessToken: String
    
    /// Optional refresh token
    public let refreshToken: String?
    
    /// Token type (usually "Bearer")
    public let tokenType: String
    
    /// Token expiration time in seconds
    public let expiresIn: TimeInterval?
    
    /// Token scope permissions
    public let scope: String?
    
    /// Computed authorization header value
    public var authorizationHeader: String { "\(tokenType) \(accessToken)" }
    
    /// Initialize with required access token
    /// - Parameters:
    ///   - accessToken: JWT access token
    ///   - refreshToken: Optional refresh token
    ///   - tokenType: Token type (default: "Bearer")
    ///   - expiresIn: Expiration time in seconds
    ///   - scope: Token scope
    public init(
        accessToken: String,
        refreshToken: String? = nil,
        tokenType: String = "Bearer",
        expiresIn: TimeInterval? = nil,
        scope: String? = nil
    )
}
```

### AuthCredentials

User login credentials.

```swift
public struct AuthCredentials: Codable {
    /// Username or email address
    public let username: String
    
    /// User password
    public let password: String
    
    /// Initialize with username and password
    /// - Parameters:
    ///   - username: Username or email
    ///   - password: User password
    public init(username: String, password: String)
}
```

### AuthRegistration

User registration data.

```swift
public struct AuthRegistration: Codable {
    /// Desired username
    public let username: String
    
    /// Email address
    public let email: String
    
    /// Account password
    public let password: String
    
    /// Optional first name
    public let firstName: String?
    
    /// Optional last name
    public let lastName: String?
    
    /// Initialize with required registration data
    /// - Parameters:
    ///   - username: Desired username
    ///   - email: Email address
    ///   - password: Account password
    ///   - firstName: Optional first name
    ///   - lastName: Optional last name
    public init(
        username: String,
        email: String,
        password: String,
        firstName: String? = nil,
        lastName: String? = nil
    )
}
```

### UserProfile

User profile information.

```swift
public struct UserProfile: Codable, Equatable {
    /// Unique user identifier
    public let id: Int
    
    /// Username
    public let username: String
    
    /// Email address
    public let email: String
    
    /// Administrator status
    public let isAdmin: Bool
    
    /// Account creation timestamp
    public let createdAt: String?
    
    /// Initialize with user data
    /// - Parameters:
    ///   - id: User ID
    ///   - username: Username
    ///   - email: Email address
    ///   - isAdmin: Admin status
    ///   - createdAt: Creation timestamp
    public init(
        id: Int,
        username: String,
        email: String,
        isAdmin: Bool,
        createdAt: String? = nil
    )
}
```

### AuthState

Authentication state enumeration.

```swift
public enum AuthState: Equatable {
    /// User is not authenticated
    case unauthenticated
    
    /// Authentication operation in progress
    case loading
    
    /// User is authenticated with token
    case authenticated(AuthToken)
    
    /// Computed property for authentication status
    public var isAuthenticated: Bool {
        if case .authenticated = self {
            return true
        }
        return false
    }
}
```

## Error Types

### AuthError

Comprehensive error enumeration for authentication operations.

```swift
public enum AuthError: Error, LocalizedError {
    // Core errors
    case invalidCredentials        // Invalid username or password
    case networkError(Error)       // Network connectivity error
    case invalidResponse           // Invalid response from server
    case tokenExpired              // Authentication token has expired
    case unauthorized              // Unauthorized access (401)
    case serverError(Int, String?) // Server error with status code
    case noToken                   // No authentication token available
    case invalidURL                // Invalid URL configuration
    case decodingError(Error)      // JSON decoding error
    case unknown(Error)            // Unknown error
    case refreshNotSupported       // Token refresh not supported

    // Enhanced error types
    case validationError([String])                    // Validation errors
    case accountLocked(unlockTime: Date?)            // Account locked
    case accountLockedWithDetails(AccountLockDetails) // Structured lockout info
    case rateLimited(retryAfter: TimeInterval)       // Rate limited (429)
    case emailNotVerified                            // Email not verified
    case passwordExpired                             // Password expired
    case insufficientPermissions                     // Insufficient permissions
    case configurationError(String)                  // Configuration error

    // HTTP status code errors
    case forbidden(String?)               // HTTP 403 - Access forbidden
    case notFound(String?)                // HTTP 404 - Resource not found
    case conflict(String?)                // HTTP 409 - Resource conflict
    case unprocessableEntity([String])    // HTTP 422 - Validation errors

    // Helper properties
    public var errorDescription: String? { /* ... */ }
    public var isRecoverable: Bool { /* ... */ }
    public var retryDelay: TimeInterval? { /* ... */ }
    public var httpStatusCode: Int? { /* ... */ }
}
```

### AccountLockDetails

Structured information about account lockout.

```swift
public struct AccountLockDetails: Equatable, Sendable {
    /// When the account will be unlocked (nil if permanent)
    public let unlockTime: Date?

    /// Reason for the lockout
    public let reason: String?

    /// Number of failed attempts that triggered lockout
    public let failedAttempts: Int?

    /// Maximum allowed attempts before lockout
    public let maxAttempts: Int?

    /// Time remaining until account is unlocked (in seconds)
    public var timeUntilUnlock: TimeInterval? { /* ... */ }
}
```

#### Error Handling Examples

```swift
do {
    let token = try await authClient.login(credentials: credentials)
} catch AuthError.forbidden(let message) {
    // HTTP 403 - Access forbidden
    print("Forbidden: \(message ?? "Access denied")")
} catch AuthError.notFound(let message) {
    // HTTP 404 - Resource not found
    print("Not found: \(message ?? "Resource not found")")
} catch AuthError.conflict(let message) {
    // HTTP 409 - Conflict (e.g., duplicate email)
    print("Conflict: \(message ?? "Resource conflict")")
} catch AuthError.unprocessableEntity(let errors) {
    // HTTP 422 - Validation errors
    errors.forEach { print("Validation: \($0)") }
} catch AuthError.rateLimited(let retryAfter) {
    // HTTP 429 - Rate limited
    print("Try again in \(retryAfter) seconds")
} catch AuthError.accountLockedWithDetails(let details) {
    // Account locked with structured info
    if let time = details.timeUntilUnlock {
        print("Unlocks in \(time) seconds")
    }
} catch AuthError.unauthorized {
    // Invalid credentials
} catch AuthError.networkError(let error) {
    // Network connectivity issues
    showNetworkError(error)
} catch {
    print("Error: \(error)")
}

// Check if error is recoverable
if error.isRecoverable, let delay = error.retryDelay {
    try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
    // Retry operation
}

// Get HTTP status code
if let statusCode = error.httpStatusCode {
    print("HTTP \(statusCode)")
}
```

## SwiftUI Components

### AuthContentView

Main authentication content wrapper.

```swift
public struct AuthContentView<LoginView: View, AuthenticatedView: View>: View {
    /// Initialize with view builders
    /// - Parameters:
    ///   - loginView: View to show when unauthenticated
    ///   - authenticatedView: View to show when authenticated
    public init(
        @ViewBuilder loginView: @escaping () -> LoginView,
        @ViewBuilder authenticatedView: @escaping () -> AuthenticatedView
    )
}
```

### AuthLoginView

Pre-built login form component.

```swift
public struct AuthLoginView: View {
    /// Initialize with customization options
    /// - Parameters:
    ///   - title: Login form title
    ///   - subtitle: Login form subtitle
    ///   - onLoginSuccess: Success callback
    public init(
        title: String = "Sign In",
        subtitle: String? = nil,
        onLoginSuccess: ((AuthToken) -> Void)? = nil
    )
}
```

### AuthDashboardView

Pre-built dashboard for authenticated users.

```swift
public struct AuthDashboardView: View {
    /// Initialize with customization options
    /// - Parameters:
    ///   - title: Dashboard title
    ///   - showProfile: Whether to show profile section
    ///   - showAdmin: Whether to show admin section
    public init(
        title: String = "Dashboard",
        showProfile: Bool = true,
        showAdmin: Bool = true
    )
}
```

### AuthRequired

Component for protecting views behind authentication.

```swift
public struct AuthRequired<Content: View>: View {
    /// Initialize with protected content
    /// - Parameter content: Content to protect
    public init(@ViewBuilder content: @escaping () -> Content)
}
```

### AuthProtected

Property wrapper for protecting individual properties.

```swift
@propertyWrapper
public struct AuthProtected<Value> {
    /// Initialize with default value
    /// - Parameter wrappedValue: Default value when unauthenticated
    public init(wrappedValue: Value)
    
    /// The protected value
    public var wrappedValue: Value { get set }
}
```

### AuthViewModel

Observable view model for authentication state.

```swift
@MainActor
public class AuthViewModel: ObservableObject {
    @Published public var isLoading = false
    @Published public var errorMessage: String?
    @Published public var isAuthenticated = false
    
    /// Initialize with auth manager
    /// - Parameter authManager: Authentication manager
    public init(authManager: AuthManager)
    
    /// Perform login
    /// - Parameters:
    ///   - username: Username or email
    ///   - password: Password
    public func login(username: String, password: String) async
    
    /// Perform registration
    /// - Parameters:
    ///   - username: Username
    ///   - email: Email
    ///   - password: Password
    public func register(username: String, email: String, password: String) async
    
    /// Perform logout
    public func logout() async
}
```

## Storage Protocols

### TokenStorage

Abstract storage interface for authentication tokens.

```swift
public protocol TokenStorage {
    func saveToken(_ token: AuthToken) async throws
    func loadToken() async throws -> AuthToken?
    func clearToken() async throws
}
```

### Built-in Implementations

#### KeychainTokenStorage

Secure storage using system keychain.

```swift
public class KeychainTokenStorage: TokenStorage {
    public init(service: String = "AuthKit")
    // Implementation details...
}
```

#### UserDefaultsTokenStorage (for testing)

Simple storage using UserDefaults (not recommended for production).

```swift
public class UserDefaultsTokenStorage: TokenStorage {
    public init(key: String = "AuthKit.token")
    // Implementation details...
}
```

## Network Abstractions

### HTTPMethod

HTTP method enumeration.

```swift
public enum HTTPMethod: String, CaseIterable {
    case GET = "GET"
    case POST = "POST"
    case PUT = "PUT"
    case PATCH = "PATCH"
    case DELETE = "DELETE"
}
```

### NetworkClient

Network operation abstraction for dependency injection and testing.

```swift
public protocol NetworkClient {
    func request<T: Codable>(
        url: URL,
        method: HTTPMethod,
        headers: [String: String]?,
        body: Data?
    ) async throws -> T
}
```

### URLSessionNetworkClient

Production network client using URLSession.

```swift
public class URLSessionNetworkClient: NetworkClient {
    public init(session: URLSession = .shared)
    
    public func request<T: Codable>(
        url: URL,
        method: HTTPMethod,
        headers: [String: String]?,
        body: Data?
    ) async throws -> T
}
```

#### Features

- Automatic JSON encoding/decoding
- HTTP status code handling
- Content-Type header management
- Error mapping to AuthError types
- Request/response logging (debug builds)

## Usage Patterns

### Dependency Injection

```swift
// Production
let networkClient = URLSessionNetworkClient()
let authClient = AuthClient(config: config, networkClient: networkClient)

// Testing
let mockClient = MockNetworkClient()
let authClient = AuthClient(config: config, networkClient: mockClient)
```

### Error Handling

```swift
func handleAuthError(_ error: Error) {
    switch error {
    case AuthError.unauthorized:
        // Redirect to login
        break
    case AuthError.serverError(let code, let message):
        // Show server error
        break
    case AuthError.networkError:
        // Show connectivity error
        break
    default:
        // Show generic error
        break
    }
}
```

### State Management

```swift
@EnvironmentObject var authManager: AuthManager

var body: some View {
    switch authManager.authState {
    case .unauthenticated:
        LoginView()
    case .loading:
        ProgressView()
    case .authenticated(let token):
        DashboardView()
    }
}
```

## JWT Utilities

### JWTParser

Parse JWT tokens without external dependencies.

```swift
public enum JWTParser {
    /// Parse a JWT token string into its components
    /// - Parameter token: The JWT token string
    /// - Returns: JWTComponents containing header, payload, and signature
    /// - Throws: JWTParseError if the token is malformed
    public static func parse(_ token: String) throws -> JWTComponents

    /// Decode a Base64URL encoded string
    /// - Parameter string: Base64URL encoded string
    /// - Returns: Decoded data
    /// - Throws: JWTParseError.invalidBase64 if decoding fails
    public static func decodeBase64URL(_ string: String) throws -> Data
}
```

### JWTComponents

Represents the parsed components of a JWT.

```swift
public struct JWTComponents {
    /// The JWT header as a dictionary
    public let header: [String: Any]

    /// The JWT payload/claims as a dictionary
    public let payload: [String: Any]

    /// The raw signature string (Base64URL encoded)
    public let signature: String

    /// The original JWT string
    public let rawToken: String

    // Standard Claims
    public var subject: String? { /* "sub" claim */ }
    public var issuer: String? { /* "iss" claim */ }
    public var audience: [String]? { /* "aud" claim */ }
    public var expirationTime: TimeInterval? { /* "exp" claim */ }
    public var expirationDate: Date? { /* "exp" as Date */ }
    public var issuedAt: TimeInterval? { /* "iat" claim */ }
    public var issuedAtDate: Date? { /* "iat" as Date */ }
    public var notBefore: TimeInterval? { /* "nbf" claim */ }
    public var jwtId: String? { /* "jti" claim */ }

    // Header Claims
    public var algorithm: String? { /* "alg" header */ }
    public var type: String? { /* "typ" header */ }

    // Convenience Methods
    public func isExpired(buffer: TimeInterval = 0) -> Bool
    public func claim<T>(_ key: String, as type: T.Type) -> T?
    public func requiredClaim<T>(_ key: String, as type: T.Type) throws -> T
}
```

### JWTParseError

```swift
public enum JWTParseError: Error, LocalizedError {
    case invalidFormat              // Not three dot-separated parts
    case invalidBase64              // Invalid Base64URL encoding
    case invalidJSON                // Invalid JSON in payload
    case missingClaim(String)       // Required claim missing
    case invalidClaimType(String, expected: String)  // Wrong claim type
}
```

### AuthToken+JWT Extension

JWT-related extensions on AuthToken.

```swift
extension AuthToken {
    /// Parse the access token as a JWT
    public func parseJWT() throws -> JWTComponents

    /// Parse the access token and return all claims
    public func parseJWTClaims() throws -> [String: Any]

    /// Get a specific claim value from the JWT
    public func getJWTClaim<T>(_ key: String, as type: T.Type) -> T?

    /// Check if the token appears to be a JWT
    public var isJWT: Bool

    // JWT Claim Properties
    public var jwtSubject: String?
    public var jwtIssuer: String?
    public var jwtExpirationDate: Date?
    public var jwtIssuedAtDate: Date?
    public var jwtId: String?
    public var jwtAudience: [String]?
    public var jwtAlgorithm: String?

    /// Check if the JWT is expired based on its "exp" claim
    public func isJWTExpired(buffer: TimeInterval = 30) -> Bool

    /// Time remaining until the JWT expires
    public var jwtTimeUntilExpiry: TimeInterval?

    // Refresh Token JWT (if refresh token is a JWT)
    public func parseRefreshTokenJWT() -> JWTComponents?
    public var isRefreshTokenJWT: Bool
}
```

---

## Response Mapping

### ResponseMappingConfiguration

Configure how AuthKit parses API responses.

```swift
public struct ResponseMappingConfiguration {
    /// Login response field mappings
    public let login: LoginResponseMapping

    /// Validation response field mappings
    public let validation: ValidationResponseMapping

    /// Refresh response field mappings
    public let refresh: RefreshResponseMapping

    /// Profile response field mappings
    public let profile: ProfileResponseMapping

    // Predefined Configurations
    public static let standardOAuth: ResponseMappingConfiguration
    public static let rubyServer: ResponseMappingConfiguration
    public static let nestedData: ResponseMappingConfiguration
}
```

### LoginResponseMapping

```swift
public struct LoginResponseMapping {
    /// Path to access token (supports dot notation)
    public let tokenPath: String

    /// Path to refresh token (optional)
    public let refreshTokenPath: String?

    /// Path to user ID
    public let userIdPath: String?

    /// Path to user email
    public let userEmailPath: String?

    /// Path to token expiration
    public let expiresInPath: String?

    /// Path to token type
    public let tokenTypePath: String?

    /// Path to scope
    public let scopePath: String?
}
```

### Usage Example

```swift
// Custom API response mapping
let config = try AuthConfig(
    baseURL: URL(string: "https://api.example.com")!,
    responseMapping: ResponseMappingConfiguration(
        login: LoginResponseMapping(
            tokenPath: "data.auth.jwt_token",
            refreshTokenPath: "data.auth.refresh",
            userIdPath: "data.user.id"
        )
    )
)
```

---

## Convenience Request Methods

### AuthManager Request Methods

Make authenticated API calls directly from AuthManager.

```swift
extension AuthManager {
    /// GET request with JSON response decoding
    public func get<T: Decodable>(
        _ url: URL,
        headers: [String: String]? = nil
    ) async throws -> T

    /// GET request returning raw data and response
    public func getData(
        _ url: URL,
        headers: [String: String]? = nil
    ) async throws -> (Data, HTTPURLResponse)

    /// POST request with JSON body and response
    public func post<T: Encodable, U: Decodable>(
        _ url: URL,
        body: T,
        headers: [String: String]? = nil
    ) async throws -> U

    /// POST request with JSON body, no response body
    public func post<T: Encodable>(
        _ url: URL,
        body: T,
        headers: [String: String]? = nil
    ) async throws

    /// PUT request with JSON body and response
    public func put<T: Encodable, U: Decodable>(
        _ url: URL,
        body: T,
        headers: [String: String]? = nil
    ) async throws -> U

    /// PATCH request with JSON body and response
    public func patch<T: Encodable, U: Decodable>(
        _ url: URL,
        body: T,
        headers: [String: String]? = nil
    ) async throws -> U

    /// DELETE request
    public func delete(
        _ url: URL,
        headers: [String: String]? = nil
    ) async throws

    /// DELETE request with response body
    public func delete<T: Decodable>(
        _ url: URL,
        headers: [String: String]? = nil
    ) async throws -> T

    /// Get an AuthenticatedRequestBuilder for complex requests
    public func requestBuilder() throws -> AuthenticatedRequestBuilder
}
```

### AuthenticatedRequestBuilder

Fluent builder for constructing authenticated URLRequests.

```swift
public class AuthenticatedRequestBuilder {
    public init(token: AuthToken)

    /// Set the request URL
    public func url(_ url: URL) -> Self

    /// Set the HTTP method
    public func method(_ method: HTTPMethod) -> Self

    /// Add a single header
    public func header(_ name: String, _ value: String) -> Self

    /// Add multiple headers
    public func headers(_ headers: [String: String]) -> Self

    /// Set raw body data
    public func body(_ data: Data) -> Self

    /// Set JSON body from Encodable
    public func jsonBody<T: Encodable>(_ value: T) throws -> Self

    /// Set JSON body from dictionary
    public func jsonBody(_ dictionary: [String: Any]) throws -> Self

    /// Set request timeout
    public func timeout(_ interval: TimeInterval) -> Self

    /// Set cache policy
    public func cachePolicy(_ policy: URLRequest.CachePolicy) -> Self

    /// Build the URLRequest
    public func build() throws -> URLRequest

    // Static Factory Methods
    public static func get(_ url: URL, token: AuthToken) -> AuthenticatedRequestBuilder
    public static func post(_ url: URL, token: AuthToken) -> AuthenticatedRequestBuilder
    public static func put(_ url: URL, token: AuthToken) -> AuthenticatedRequestBuilder
    public static func patch(_ url: URL, token: AuthToken) -> AuthenticatedRequestBuilder
    public static func delete(_ url: URL, token: AuthToken) -> AuthenticatedRequestBuilder
}
```

### Usage Example

```swift
// Simple one-liner requests
let user: User = try await authManager.get(url)
let created: User = try await authManager.post(url, body: request)

// Complex request with builder
let request = try authManager.requestBuilder()
    .url(URL(string: "https://api.example.com/upload")!)
    .method(.POST)
    .jsonBody(["name": "file.txt", "size": 1024])
    .header("X-Custom-Header", "value")
    .timeout(120)
    .build()

let (data, response) = try await URLSession.shared.data(for: request)
```

---

## Best Practices

1. **Always use HTTPS** for production authentication endpoints
2. **Store tokens securely** using KeychainTokenStorage
3. **Handle all error cases** appropriately in your UI
4. **Use dependency injection** for testing
5. **Validate tokens** before making authenticated requests
6. **Implement proper logout** to clear all stored data
7. **Use AuthManager** for SwiftUI apps for reactive state management
8. **Test authentication flows** thoroughly with both unit and integration tests

## Migration Guide

### From Version 1.0 to 2.0

- `AuthClient.init(baseURL:)` now uses `.default` endpoints by default
- `TokenStorage` protocol now uses async/await instead of completion handlers
- `AuthManager` is now marked with `@MainActor` for thread safety
- Error types have been expanded with more specific cases

### Ruby Server Migration

To migrate from OAuth endpoints to Ruby server endpoints:

```swift
// Before
let config = AuthConfig(baseURL: baseURL, endpoints: .default)

// After
let config = AuthConfig(baseURL: baseURL, endpoints: .rubyServer)
```

---

For more information, see the [main README](../README.md) and [examples](../Examples/).