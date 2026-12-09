# AuthKit.swift

A comprehensive Swift authentication library providing simple, flexible, and secure authentication flows for iOS, macOS, and server-side Swift applications.

[![Swift](https://img.shields.io/badge/Swift-5.9+-orange.svg)](https://swift.org)
[![Platforms](https://img.shields.io/badge/Platforms-iOS%2013%2B%20|%20macOS%2010.15%2B%20|%20tvOS%2013%2B%20|%20watchOS%206%2B-green.svg)](https://swift.org)
[![SPM](https://img.shields.io/badge/SPM-Compatible-blue.svg)](https://swift.org/package-manager)

## Features

- 🔐 **Complete Authentication Flow**: Login, registration, logout, and token management
- 📧 **Email Verification**: Built-in email verification workflow with auto-login support
- 🔑 **Password Management**: Forgot password, reset password, and change password flows
- 🔄 **Automatic Token Refresh**: Seamless token renewal with fallback strategies
- ✅ **Token Validation**: Built-in token verification and expiry handling with buffered checks
- 🌐 **URLSession Integration**: Authenticated URLSession with automatic token injection
- 🎯 **Profile Management**: User profile retrieval and management
- 👑 **Admin Operations**: Administrative user management capabilities
- ⚙️ **Flexible Response Mapping**: Configure AuthKit to work with any API response structure using dot-notation paths
- 🔍 **JWT Parsing**: Extract claims from JWT tokens without external dependencies
- 📡 **Convenience Request Methods**: Simple `get()`, `post()`, `put()`, `delete()` methods with automatic auth
- ⚠️ **Enhanced Error Types**: Granular error handling with `forbidden`, `notFound`, `conflict`, and more
- 💾 **Secure Token Storage**: Keychain-based secure token persistence
- 🚀 **SwiftUI Integration**: Ready-to-use UI components for all authentication flows (iOS 15+, macOS 12+)
- 🧪 **Comprehensive Testing**: Full test coverage with integration tests
- 📱 **Wide Platform Support**: Core library supports iOS 13+, macOS 10.15+, tvOS 13+, watchOS 6+, and Linux

## Architecture

AuthKit follows a modular, protocol-based architecture:

- **AuthClient**: Core authentication operations
- **AuthManager**: High-level state management with Combine support
- **NetworkClient**: Abstracted networking layer for easy testing
- **TokenStorage**: Secure persistent storage interface
- **AuthKitUI**: SwiftUI components for authentication flows

## Platform Support

AuthKit provides broad platform support with a split between core functionality and UI components:

### Core Library (AuthKit)
Supports iOS 13+, macOS 10.15+, tvOS 13+, watchOS 6+, and Linux:
- ✅ All authentication operations (login, register, logout, token management)
- ✅ Email verification and password management
- ✅ Automatic token refresh and validation
- ✅ URLSession integration with automatic token injection
- ✅ Custom URLProtocol support
- ✅ Profile and admin operations
- ✅ Keychain-based secure storage

**iOS 13-14 Compatibility:** The core library uses `URLSession` compatibility extensions to support older iOS versions while maintaining optimal performance on iOS 15+.

### UI Components (AuthKitUI)
Requires iOS 15+, macOS 12+ for SwiftUI features:
- Login and registration views
- Email verification UI
- Password management views (forgot/reset/change)
- Dashboard and protected content components

This split allows you to use the core authentication functionality on older platforms while providing modern UI components where available.

## Quick Start

### Installation

#### Swift Package Manager

Add AuthKit to your project:

```swift
dependencies: [
    .package(url: "https://github.com/yourusername/AuthKit.swift.git", from: "1.0.0")
]
```

#### Xcode

1. Open your project in Xcode
2. Go to File → Swift Packages → Add Package Dependency
3. Enter the repository URL
4. Select the version and add to your target

### Basic Setup

```swift
import AuthKit

// Standard OAuth configuration (default)
let config = try AuthConfig(
    baseURL: URL(string: "https://your-api.com")!,
    endpoints: .default
)

// Custom endpoints with response mapping for non-OAuth APIs
let customConfig = try AuthConfig(
    baseURL: URL(string: "https://your-api.com")!,
    endpoints: AuthEndpoints(
        login: "/login",
        register: "/register",
        refresh: "/refresh",
        logout: "/logout",
        validate: "/verify"
    ),
    responseMapping: ResponseMappingConfiguration(
        login: LoginResponseMapping(
            tokenPath: "token",
            userIdPath: "user_id"
        )
    )
)

let authClient = AuthClient(config: config)

// The Ruby/Sinatra auth server (auth.reidchatham.com): OAuth 2.0 token endpoint
let rubyConfig = try AuthConfig.rubyAuthServer()   // or .rubyAuthServer(baseURL: yourServerURL)
```

### State Management with AuthManager

For SwiftUI apps, use `AuthManager` for reactive state management:

```swift
import AuthKit
import SwiftUI

@main
struct MyApp: App {
    @StateObject private var authManager = AuthManager(
        client: AuthClient(config: try! AuthConfig(
            baseURL: URL(string: "https://api.example.com")!,
            endpoints: .default
        ))
    )
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(authManager)
        }
    }
}
```

## Usage Guide

### Authentication Operations

#### User Registration

```swift
let registration = AuthRegistration(
    username: "newuser",
    email: "user@example.com",
    password: "SecurePassword123!",
    firstName: "John",
    lastName: "Doe"
)

do {
    let token = try await authClient.register(registration: registration)
    print("Registration successful: \(token.accessToken)")
} catch AuthError.serverError(let code, let message) {
    if code == 422 {
        print("Validation error: \(message ?? "Invalid data")")
    }
} catch {
    print("Registration failed: \(error)")
}
```

#### User Login

```swift
let credentials = AuthCredentials(
    username: "user@example.com", 
    password: "password"
)

do {
    let token = try await authClient.login(credentials: credentials)
    print("Login successful: \(token.accessToken)")
} catch AuthError.unauthorized {
    print("Invalid credentials")
} catch AuthError.serverError(423, let message) {
    print("Account locked: \(message ?? "Too many failed attempts")")
} catch {
    print("Login failed: \(error)")
}
```

#### Token Management

```swift
// Validate token
let isValid = try await authClient.validateToken(token)

// Refresh token (automatic fallback for Ruby servers)
let newToken = try await authClient.refreshToken(currentToken)

// Logout
try await authClient.logout(token: token)
```

#### User Profile Management

```swift
// Get current user profile
let profile = try await authClient.getProfile(token: token)
print("Welcome \(profile.username)!")

// Check admin status
if profile.isAdmin {
    // Access admin features
    let users = try await authClient.listUsers(token: token)
    print("Total users: \(users.count)")
}
```

### SwiftUI Integration

AuthKit includes ready-to-use SwiftUI components:

#### Authentication Views

```swift
import AuthKitUI

struct ContentView: View {
    @EnvironmentObject var authManager: AuthManager
    
    var body: some View {
        AuthContentView(
            loginView: { AuthLoginView() },
            authenticatedView: { DashboardView() }
        )
    }
}
```

#### Protected Views

```swift
struct SettingsView: View {
    var body: some View {
        AuthRequired {
            VStack {
                Text("Settings")
                // Protected content here
            }
        }
    }
}
```

#### Login Form

```swift
struct CustomLoginView: View {
    var body: some View {
        AuthLoginView(
            title: "Welcome Back",
            subtitle: "Sign in to continue",
            onLoginSuccess: { token in
                print("Login successful!")
            }
        )
    }
}
```

### Configuration Options

#### Standard OAuth Configuration

For standard OAuth 2.0 servers:

```swift
let config = try AuthConfig(
    baseURL: URL(string: "https://api.example.com")!,
    endpoints: .default
)
```

**Default Endpoints:**
- Login: `/auth/login`
- Register: `/auth/register`
- Token Refresh: `/auth/refresh`
- Logout: `/auth/logout`
- Token Validation: `/auth/validate`

#### Ruby/Sinatra Auth Server

For the Ruby/Sinatra auth server (`auth-server`, deployed at `https://auth.reidchatham.com`):

```swift
let config = try AuthConfig.rubyAuthServer()  // defaults to https://auth.reidchatham.com
let client = AuthClient(config: config)

let token = try await client.login(credentials: AuthCredentials(username: "reid", password: password))
let profile = try await client.getProfile(token: token)   // profile.isAdmin
let refreshed = try await client.refreshToken(token)
try await client.logout(token: refreshed)
```

The preset combines `AuthEndpoints.rubyAuthServer`, `AuthRequestBodyMapping.rubyAuthServer`,
`TokenValidationRule.requiresValidField` and an `X-API-Version: 2` header:

| Operation | Request |
|---|---|
| Login | `POST /oauth/token` `{"grant_type": "password", "username", "password"}` |
| Refresh | `POST /oauth/token` `{"grant_type": "refresh_token", "refresh_token"}` |
| Register | `POST /register` (answers with an OAuth 2.0 token response because of `X-API-Version: 2`) |
| Validate | `GET /verify`, which must answer `{"valid": true}` |
| Logout | `POST /logout` |
| Profile | `GET /profile` → `{id, username, email, is_admin}` |
| Admin users | `GET /admin/users` |
| Email verification | `POST /verify_email`, `POST /resend_verification` |
| Passwords | `POST /forgot_password`, `POST /reset_password` `{token, password}`, `POST /change_password` |

The token endpoint answers bad credentials with `400 {"error": "invalid_grant"}`, which surfaces as
`AuthError.serverError(400, body)`, not `.unauthorized`. `/logout` does not revoke the refresh token on
the server.

To send headers with every request to another server, pass `additionalHeaders` to `AuthConfig`:

```swift
let config = try AuthConfig(
    baseURL: URL(string: "https://api.example.com")!,
    additionalHeaders: ["X-API-Version": "2"]
)
```

A header the request sets itself, such as `Authorization`, takes precedence.

#### Custom Endpoints

```swift
let customEndpoints = AuthEndpoints(
    login: "/api/v1/auth/signin",
    register: "/api/v1/auth/signup",
    refresh: "/api/v1/auth/refresh-token",
    logout: "/api/v1/auth/signout",
    validate: "/api/v1/auth/verify",
    profile: "/api/v1/user/profile",
    adminUsers: "/api/v1/admin/users",
    verifyEmail: "/api/v1/auth/verify-email",
    resendVerification: "/api/v1/auth/resend-verification",
    forgotPassword: "/api/v1/auth/forgot-password",
    resetPassword: "/api/v1/auth/reset-password",
    changePassword: "/api/v1/auth/change-password"
)

let config = AuthConfig(
    baseURL: URL(string: "https://your-api.com")!,
    endpoints: customEndpoints
)
```

#### Token Storage Configuration

```swift
// Using Keychain storage (default)
let authManager = AuthManager(
    client: authClient,
    tokenStorage: KeychainTokenStorage()
)

// Custom storage implementation
class CustomTokenStorage: TokenStorage {
    func saveToken(_ token: AuthToken) async throws {
        // Your custom storage logic
    }
    
    func loadToken() async throws -> AuthToken? {
        // Your custom retrieval logic
    }
    
    func clearToken() async throws {
        // Your custom clearing logic
    }
}
```

## Advanced Features

### Email Verification

AuthKit provides complete email verification workflow with optional auto-login after verification.

#### Backend API

```swift
// Verify email with token
try await authManager.verifyEmail(token: "verification-token-from-email")

// Resend verification email
try await authManager.resendVerificationEmail(email: "user@example.com")
```

#### SwiftUI Components

```swift
import AuthKitUI

struct VerificationView: View {
    @EnvironmentObject var authManager: AuthManager

    var body: some View {
        EmailVerificationView(
            email: "user@example.com",
            onVerified: {
                print("Email verified successfully!")
            }
        )
    }
}
```

**Features:**
- Verification code input with validation
- Automatic resend functionality
- Auto-login support after verification
- Platform-specific styling (iOS/macOS)

### Password Management

Complete password management flows including forgot password, reset, and change password.

#### Forgot Password Flow

```swift
// Send password reset email
try await authManager.forgotPassword(email: "user@example.com")
```

#### Reset Password Flow

```swift
// Reset password with token from email
try await authManager.resetPassword(
    token: "reset-token-from-email",
    newPassword: "newSecurePassword123"
)
```

#### Change Password Flow

```swift
// Change password when authenticated
try await authManager.changePassword(
    currentPassword: "oldPassword",
    newPassword: "newPassword123"
)
```

#### SwiftUI Components

AuthKit provides ready-made UI components for all password management flows:

```swift
import AuthKitUI

// Forgot Password View
struct ForgotView: View {
    @EnvironmentObject var authManager: AuthManager

    var body: some View {
        ForgotPasswordView()
    }
}

// Reset Password View
struct ResetView: View {
    @EnvironmentObject var authManager: AuthManager
    let resetToken: String

    var body: some View {
        ResetPasswordView(resetToken: resetToken)
    }
}

// Change Password View
struct ChangeView: View {
    @EnvironmentObject var authManager: AuthManager

    var body: some View {
        ChangePasswordView()
    }
}
```

**Features:**
- Password validation (min 8 characters)
- Password confirmation matching
- Show/hide password toggle
- Real-time validation feedback
- Success/error messaging
- Platform-specific styling

### URLSession Integration

AuthKit provides authenticated URLSession wrappers that automatically inject authentication tokens and handle token refresh on 401 responses.

#### Authenticated URLSession

```swift
// Create authenticated session
let session = authManager.createAuthenticatedURLSession()

// Make requests - tokens are injected automatically
let (data, response) = try await session.data(from: URL(string: "https://api.example.com/protected")!)

// Automatic 401 handling and token refresh
let request = URLRequest(url: URL(string: "https://api.example.com/user")!)
let (userData, _) = try await session.data(for: request)
```

#### Request Interceptor Pattern

For advanced use cases, use the interceptor pattern:

```swift
// Create custom interceptor
class CustomInterceptor: AuthRequestInterceptor {
    func adapt(_ request: URLRequest) async throws -> URLRequest {
        var modified = request
        // Add custom headers, modify request
        return modified
    }

    func retry(_ request: URLRequest, for response: HTTPURLResponse, dueTo error: Error?) async -> Bool {
        // Custom retry logic
        return response.statusCode == 401
    }
}

// Use with InterceptedURLSession
let interceptor = authManager.createRequestInterceptor()
let session = authManager.createInterceptedURLSession(interceptor: interceptor)

let (data, response) = try await session.data(from: apiURL)
```

**Features:**
- Automatic Bearer token injection
- Automatic token refresh on 401 Unauthorized
- Configurable retry behavior
- Support for custom interceptors
- Works with any URLSession-based API

#### Custom URLProtocol (System-Wide)

For maximum convenience, register a custom URLProtocol that automatically authenticates **ALL** URLSession requests in your app:

```swift
// Basic registration - authenticates all requests
authManager.registerCustomURLProtocol()

// Now ALL URLSession requests are automatically authenticated
let (data, _) = try await URLSession.shared.data(from: URL(string: "https://api.example.com/user")!)
// Token automatically injected!

// With request filtering
authManager.registerCustomURLProtocol { request in
    // Only intercept requests to your API
    return request.url?.host == "api.example.com"
}

// Advanced version with automatic 401 retry
authManager.registerAdvancedURLProtocol { request in
    return request.url?.host == "api.example.com"
}
// This version automatically refreshes tokens on 401 and retries

// Unregister when done
authManager.unregisterCustomURLProtocol()
authManager.unregisterAdvancedURLProtocol()
```

**Use Cases:**
- Working with third-party SDKs that use URLSession
- Adding authentication to existing networking code without modifications
- Centralized authentication for entire app

**Warning:** Custom URLProtocol affects ALL URLSession requests. Use `shouldInterceptRequest` to filter.

### Response Format Support

AuthKit supports standard OAuth 2.0 response format out of the box:

```swift
// Standard OAuth format (default)
{"access_token": "jwt_token", "refresh_token": "refresh", "token_type": "Bearer", "expires_in": 3600}
```

For APIs with custom response formats, use ResponseMappingConfiguration (see below).

### Flexible Response Mapping

AuthKit can work with **any** API response structure using configurable response mapping. This is useful when integrating with APIs that have non-standard response formats.

```swift
// Custom API response mapping
let config = try AuthConfig(
    baseURL: URL(string: "https://api.example.com")!,
    responseMapping: ResponseMappingConfiguration(
        login: LoginResponseMapping(
            tokenPath: "data.jwt_token",           // Nested path
            refreshTokenPath: "data.refresh",
            userIdPath: "data.user.id",
            userEmailPath: "data.user.email"
        ),
        validation: ValidationResponseMapping(
            validPath: "status.authenticated",
            userIdPath: "status.user_id"
        )
    )
)

// Predefined mappings available:
let standardOAuth = ResponseMappingConfiguration.standardOAuth  // OAuth 2.0
let nestedData = ResponseMappingConfiguration.nestedData        // Modern APIs with nested data
```

**Dot-notation paths** allow extraction from deeply nested JSON structures:
```swift
// Response: {"data": {"user": {"token": "abc123"}}}
tokenPath: "data.user.token"  // Extracts "abc123"
```

### JWT Parsing Utilities

Parse JWT tokens to extract claims without external dependencies:

```swift
// Parse JWT from token
let token = AuthToken(accessToken: jwtString)

// Check if token is a JWT
if token.isJWT {
    // Access standard claims
    print(token.jwtSubject)        // User ID from "sub" claim
    print(token.jwtExpirationDate) // Expiry from "exp" claim
    print(token.jwtIssuer)         // Issuer from "iss" claim
    print(token.jwtAlgorithm)      // "HS256" from header

    // Check expiration with buffer
    if token.isJWTExpired(buffer: 60) {
        // Token expires within 60 seconds
    }
}

// Extract custom claims
let customClaim: String? = token.getJWTClaim("custom_field")

// Full JWT parsing
let components = try token.parseJWT()
print(components.header)   // JWT header dictionary
print(components.payload)  // JWT payload/claims dictionary
print(components.audience) // ["app1", "app2"] from "aud" claim
```

**Available JWT Properties:**
- `jwtSubject` - Subject (user ID) from "sub" claim
- `jwtIssuer` - Issuer from "iss" claim
- `jwtAudience` - Audience(s) from "aud" claim
- `jwtExpirationDate` - Expiry date from "exp" claim
- `jwtIssuedAtDate` - Issue date from "iat" claim
- `jwtId` - JWT ID from "jti" claim
- `jwtAlgorithm` - Algorithm from header

### Convenience Request Methods

Make authenticated API calls directly from `AuthManager` with simple one-liners:

```swift
// Simple GET with automatic JSON decoding
let user: User = try await authManager.get(url)

// POST with JSON body
let created: User = try await authManager.post(url, body: createRequest)

// PUT/PATCH updates
let updated: User = try await authManager.put(url, body: updateRequest)
let patched: User = try await authManager.patch(url, body: patchRequest)

// DELETE
try await authManager.delete(url)

// Raw data access
let (data, response) = try await authManager.getData(url)
```

**Fluent Request Builder** for complex requests:

```swift
let request = try authManager.requestBuilder()
    .url(URL(string: "https://api.example.com/users")!)
    .method(.POST)
    .jsonBody(["name": "John", "email": "john@example.com"])
    .header("X-Custom-Header", "value")
    .timeout(120)
    .cachePolicy(.reloadIgnoringLocalCacheData)
    .build()

let (data, response) = try await URLSession.shared.data(for: request)
```

**Features:**
- Automatic Authorization header injection
- 401 retry with token refresh
- JSON encoding/decoding
- Custom headers support
- Type-safe generic responses

### Token Expiry Management

AuthKit provides intelligent token expiry handling with buffered checks to avoid edge cases:

```swift
// Check if token is locally valid (not expired with 30s buffer)
if token.isLocallyValid {
    // Safe to use token
}

// Custom buffer for different use cases
if token.isLocallyExpired(buffer: 300) {  // 5-minute buffer
    // Token expires within 5 minutes, consider refreshing
}

// Get time remaining until expiry
if let remaining = token.timeUntilExpiry {
    print("Token expires in \(remaining) seconds")
}

// Optimized validation - skips network if locally valid
let isValid = try await authManager.validateCurrentToken()

// Force server validation when needed
let serverValid = try await authManager.validateCurrentToken(forceServerValidation: true)
```

### Enhanced Error Handling

AuthKit provides granular error types for precise error handling:

```swift
do {
    let token = try await authClient.login(credentials: credentials)
} catch AuthError.forbidden(let message) {
    // HTTP 403 - Access denied
    print("Forbidden: \(message ?? "Access denied")")
} catch AuthError.notFound(let message) {
    // HTTP 404 - Resource not found
    print("Not found: \(message ?? "Resource not found")")
} catch AuthError.conflict(let message) {
    // HTTP 409 - Conflict (e.g., duplicate email)
    print("Conflict: \(message ?? "Resource conflict")")
} catch AuthError.unprocessableEntity(let errors) {
    // HTTP 422 - Validation errors
    for error in errors {
        print("Validation: \(error)")
    }
} catch AuthError.rateLimited(let retryAfter) {
    // HTTP 429 - Rate limited
    print("Try again in \(retryAfter) seconds")
} catch AuthError.accountLockedWithDetails(let details) {
    // Account lockout with structured info
    if let unlockTime = details.unlockTime {
        print("Locked until \(unlockTime)")
    }
    if let reason = details.reason {
        print("Reason: \(reason)")
    }
    if let timeRemaining = details.timeUntilUnlock {
        print("Unlocks in \(timeRemaining) seconds")
    }
} catch {
    print("Error: \(error)")
}

// Check if error is recoverable
if error.isRecoverable {
    if let delay = error.retryDelay {
        // Wait and retry
        try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
    }
}

// Get HTTP status code from error
if let statusCode = error.httpStatusCode {
    print("HTTP \(statusCode)")
}
```

### Error Handling

```swift
do {
    let token = try await authClient.login(credentials: credentials)
} catch AuthError.unauthorized {
    // Invalid credentials
} catch AuthError.serverError(let code, let message) {
    switch code {
    case 422:
        // Validation errors
        handleValidationError(message)
    case 423:
        // Account locked
        handleAccountLocked(message)
    case 429:
        // Rate limited
        handleRateLimit(message)
    default:
        // Other server errors
        handleServerError(code, message)
    }
} catch AuthError.networkError(let error) {
    // Network connectivity issues
    handleNetworkError(error)
} catch AuthError.decodingError(let error) {
    // Response parsing issues
    handleParsingError(error)
} catch {
    // Unexpected errors
    handleUnknownError(error)
}
```

### Testing Support

AuthKit includes comprehensive testing utilities:

```swift
import AuthKit

// Mock network client for testing
let mockClient = MockNetworkClient()
mockClient.standardTokenResponse = TokenResponseData(
    accessToken: "test_token",
    refreshToken: nil,
    tokenType: "Bearer",
    expiresIn: 3600,
    scope: nil
)

let authClient = AuthClient(
    config: config,
    networkClient: mockClient
)

// Test your authentication flows
let token = try await authClient.login(credentials: testCredentials)
XCTAssertEqual(token.accessToken, "test_token")
```

## Examples

The repository includes several complete examples:

### 1. CLI Tool (`Examples/AuthCLI/`)

A command-line interface demonstrating all AuthKit features:

```bash
cd Examples/AuthCLI
swift run AuthCLI --help
```

### 2. SwiftUI App (`Examples/AuthKitExample/`)

A complete iOS/macOS app with authentication flows:

- User registration and login
- Profile management
- Protected views
- Admin dashboard
- Custom UI components

### 3. Vapor Server Integration (`Examples/VaporAuthExample/`)

Server-side Swift integration with Vapor framework.

## API Reference

### Core Classes

#### AuthClient

The main interface for authentication operations:

```swift
public protocol AuthClientProtocol {
    func login(credentials: AuthCredentials) async throws -> AuthToken
    func register(registration: AuthRegistration) async throws -> AuthToken
    func refreshToken(_ token: AuthToken) async throws -> AuthToken
    func logout(token: AuthToken) async throws
    func validateToken(_ token: AuthToken) async throws -> Bool
    func getProfile(token: AuthToken) async throws -> UserProfile
    func listUsers(token: AuthToken) async throws -> [UserProfile]
}
```

#### AuthManager

High-level state management with Combine support:

```swift
@MainActor
public class AuthManager: ObservableObject {
    @Published public var authState: AuthState = .unauthenticated
    @Published public var currentToken: AuthToken?
    @Published public var userProfile: UserProfile?
    
    public func login(credentials: AuthCredentials) async throws
    public func register(registration: AuthRegistration) async throws
    public func logout() async throws
    public func refreshTokenIfNeeded() async throws
}
```

#### AuthState

```swift
public enum AuthState {
    case unauthenticated
    case loading
    case authenticated(AuthToken)
}
```

### Models

#### AuthToken

```swift
public struct AuthToken: Codable {
    public let accessToken: String
    public let refreshToken: String?
    public let tokenType: String
    public let expiresIn: TimeInterval?
    public let scope: String?
}
```

#### AuthCredentials

```swift
public struct AuthCredentials: Codable {
    public let username: String
    public let password: String
}
```

#### AuthRegistration

```swift
public struct AuthRegistration: Codable {
    public let username: String
    public let email: String
    public let password: String
    public let firstName: String?
    public let lastName: String?
}
```

#### UserProfile

```swift
public struct UserProfile: Codable {
    public let id: Int
    public let username: String
    public let email: String
    public let isAdmin: Bool
    public let createdAt: String?
}
```

### Error Types

```swift
public enum AuthError: Error {
    case invalidCredentials
    case networkError(Error)
    case invalidResponse
    case tokenExpired
    case unauthorized
    case serverError(Int, String?)
    case noToken
    case invalidURL
    case decodingError(Error)
    case unknown(Error)
    case refreshNotSupported
}
```

## Testing

Run the test suite:

```bash
# All tests
swift test

# Unit tests only
swift test --filter AuthClientTests

# Integration tests
swift test --filter AuthKitServerCompatibilityTests

# Specific test
swift test --filter testLoginWithStandardOAuthFormat
```

### Test Coverage

- ✅ Authentication flows (login, register, logout)
- ✅ Token management (validation, refresh)
- ✅ Profile operations
- ✅ Admin functions
- ✅ Error handling
- ✅ Custom response mapping
- ✅ Concurrent operations
- ✅ UI components

## Requirements

- **iOS**: 13.0+
- **macOS**: 10.15+
- **tvOS**: 13.0+
- **watchOS**: 6.0+
- **Linux**: Ubuntu 18.04+
- **Swift**: 5.9+

## Contributing

1. Fork the repository
2. Create a feature branch
3. Add tests for new functionality
4. Ensure all tests pass
5. Submit a pull request

## License

AuthKit is available under the MIT license. See the [LICENSE](LICENSE) file for more info.

## Support

- 📖 [Documentation](./docs/)
- 💬 [Discussions](https://github.com/yourusername/AuthKit.swift/discussions)
- 🐛 [Issues](https://github.com/yourusername/AuthKit.swift/issues)
- 📧 Email: support@authkit.dev

---

Built with ❤️ using Swift