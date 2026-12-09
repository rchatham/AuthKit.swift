# AuthKit.swift Migration Guide

This guide helps you migrate to AuthKit.swift from other authentication libraries or implement new features added in recent versions.

## Table of Contents

- [Feature Comparison](#feature-comparison)
- [Migrating from Original AuthKit](#migrating-from-original-authkit)
- [Upgrading to 0.2.0](#upgrading-to-020)
- [Upgrading to Latest Version](#upgrading-to-latest-version)
- [New Capabilities](#new-capabilities)
- [Breaking Changes](#breaking-changes)

## Feature Comparison

AuthKit.swift provides a modern, Swift-native authentication library with enhanced capabilities:

| Feature | AuthKit.swift | Original AuthKit | Notes |
|---------|--------------|------------------|-------|
| Swift Concurrency | async/await | Callbacks | Native Swift 5.5+ support |
| Combine Support | Full | Partial | @Published properties |
| Response Mapping | Flexible | Fixed | Works with any API |
| JWT Parsing | Built-in | None | Zero dependencies |
| Error Handling | Granular | Basic | HTTP status code mapping |
| Platform Support | iOS 13+, macOS 10.15+ | iOS 11+ | Modern platform APIs |
| Token Storage | Keychain | Keychain | Same secure storage |
| URLProtocol | Full support | None | Global request interception |

## Migrating from Original AuthKit

### 1. Update Configuration

**Before (Original AuthKit):**
```swift
let config = AuthConfig(baseURL: "https://api.example.com")
let client = AuthClient(config: config)
```

**After (AuthKit.swift):**
```swift
let config = AuthConfig(
    baseURL: URL(string: "https://api.example.com")!,
    endpoints: .default  // or .rubyServer
)
let client = AuthClient(config: config)
```

### 2. Update Authentication Calls

**Before (Callbacks):**
```swift
client.login(username: "user", password: "pass") { result in
    switch result {
    case .success(let token):
        print("Logged in: \(token)")
    case .failure(let error):
        print("Error: \(error)")
    }
}
```

**After (async/await):**
```swift
do {
    let credentials = AuthCredentials(username: "user", password: "pass")
    let token = try await client.login(credentials: credentials)
    print("Logged in: \(token)")
} catch {
    print("Error: \(error)")
}
```

### 3. Update State Management

**Before (Manual state tracking):**
```swift
class AuthManager {
    var isLoggedIn = false
    var currentToken: String?

    func checkAuth() {
        // Manual implementation
    }
}
```

**After (Built-in AuthManager):**
```swift
let authManager = AuthManager(client: authClient)

// Observe state changes
authManager.$authState
    .sink { state in
        switch state {
        case .authenticated: print("Logged in")
        case .unauthenticated: print("Logged out")
        case .loading: print("Loading...")
        }
    }
    .store(in: &cancellables)
```

### 4. Update Error Handling

**Before:**
```swift
if case .failure(let error) = result {
    if error.code == 401 {
        // Unauthorized
    } else if error.code == 403 {
        // Forbidden
    }
}
```

**After:**
```swift
do {
    try await client.login(credentials: credentials)
} catch AuthError.unauthorized {
    // 401 - Session expired
} catch AuthError.forbidden(let message) {
    // 403 - Access denied
} catch AuthError.notFound(let message) {
    // 404 - Resource not found
} catch AuthError.conflict(let message) {
    // 409 - Resource conflict
} catch AuthError.rateLimited(let retryAfter) {
    // 429 - Rate limited
} catch {
    // Other errors
}
```

## Upgrading to 0.2.0

0.2.0 moves the auth hardening that lived in the Botsworth app into AuthKit. Most of it is additive. The changes below alter existing behavior; check each one against how you use AuthKit.

`AuthKit.version` now reports `0.2.0`. Earlier builds reported `1.0.0` while the only tag was `v0.1.0`; the number now follows the tags.

### Behavior changes

**A 401 can now end the session.** `AuthManager.get`, `post` and the other convenience requests recover through `SessionScopedAuthorizer`:

| Situation | Before | Now |
|---|---|---|
| The retry after a refresh is also rejected | throws `unauthorized`, session kept | ends the session, throws `tokenExpired` |
| The refresh fails | throws `unauthorized` (session already cleared) | throws `tokenExpired` |
| 401 for a session with no refresh token | throws `unauthorized`, session kept | ends the session, throws `tokenExpired` |
| 401 for a credential a concurrent request already refreshed | throws `unauthorized` | retries once with the newer credential |
| Transport or non-HTTP failure on the retry | throws `unauthorized` | throws the real error |

If you send requests to hosts whose 401 should not sign the user out, use `SessionScopedAuthorizer` directly with `Options(endsSessionOnFinalRejection: false)`.

**The URLSession wrappers are session-scoped.** Sessions from `createAuthenticatedURLSession()` and `createInterceptedURLSession()` used to refresh whatever session was current when any 401 arrived. They now refresh only the session the rejected request was sent for, retry once, and return the final response. They never end the session. A request that already has an `Authorization` header is sent unchanged; before, the session's token replaced it. `InterceptedURLSession` used to retry without limit while its interceptor asked; it now stops after `maxRetryCount` retries (default 1).

**`validateToken` reads the response body.** A `200 {"valid": false}` response now means invalid. `validateCurrentToken` then clears the session, and `refreshToken` on a token without a refresh token throws `noToken`. A response without a `valid` field still means valid.

**Mapped responses use your `NetworkClient`.** With a `ResponseMapping` configured, login, register and refresh used to call `URLSession.shared` directly. They now go through the injected client, so a 401 throws `unauthorized` (it used to surface as a decoding error) and your transport, mocks and status mapping apply.

**Token responses are read tolerantly.** Without a mapping, the client accepts `access_token`, `accessToken` or `token`, and reads `user_id` into `AuthToken.userId`, which used to be nil after login. A refresh response that omits `scope` now keeps the old scope.

**Endpoints.** `AuthConfig` accepts endpoints with or without a leading slash and always appends them to the base URL's path. It now validates the optional endpoints too, and rejects an endpoint containing a query, a fragment, `.`/`..` segments or an absolute URL.

**Nothing is printed.** AuthKit and AuthKitUI no longer call `print`. Diagnostics go to an `AuthLogger`, by default the unified logging system under the `AuthKit` subsystem. Pass `logger:` to `AuthManager` to redirect or silence them. `"\(token)"`, `"\(credentials)"` and `"\(authState)"` now produce redacted text.

**The Vapor server needs `JWT_SECRET` outside development.** It used to fall back to a hardcoded secret in every environment except production. It now refuses to start in staging, testing or any other non-development environment when the secret is missing, blank, shorter than 32 characters or a known placeholder. `Server/docker-compose.yml` no longer supplies a default. The development fallback changed, so tokens issued by a local development server before the upgrade stop verifying.

### Deprecations

`refreshToken(ifCurrentAccessTokenMatches:)` and `logout(ifCurrentAccessTokenMatches:)` are deprecated. Bearer text cannot tell a replacement session that holds an identical token from the original. Capture `credentialSnapshot()` and use the `ifCurrentCredentialMatches:` overloads, or let `SessionScopedAuthorizer` do it.

### New API

| Need | Use |
|---|---|
| Recover from a 401 without touching another session | `SessionScopedAuthorizer`, `AuthRequestReplayGuard` ([guide](docs/session-identity.md)) |
| Tell "signed out" from "session expired" | `AuthManager.validCredential()` |
| A profile with a UUID id, `name` and `isEmailVerified` | `AuthUserProfile`, `fetchUserProfile(token:)` |
| A server whose token field is `token`, or whose fields vary | fallback paths on `LoginResponseMapping` / `TokenRefreshMapping` |
| A server that wants `{email, password, name}` and `refreshToken` | `AuthConfig(requestBodies: .vaporServer)`, `AuthEndpoints.vaporServer` |
| Validate a sign-in or registration form before submitting | `SignInValidation`, `RegistrationValidation`, `EmailValidator`, `CredentialPolicy` |
| A client for only some operations | implement the five required `AuthClientProtocol` methods; the rest default to "not supported" |
| A placeholder client when no backend is configured | `UnavailableAuthClient(reason:)` |
| Storage that never touches the Keychain | `InMemoryTokenStorage` |
| A session with no shared cache, cookies or credentials | `URLSessionConfiguration.authKitIsolated()` |
| Test doubles | the `AuthKitTesting` product: `ScriptedAuthClient`, `RecordingNetworkClient`, `RecordingAuthLogger` |
| Reject weak JWT secrets in your own server | `JWTSecretPolicy` in the `AuthKitServer` product, now available from the root package |

### Using AuthKit with its own Vapor server

The default client could not register, refresh, reset a password or decode a profile against the server in `Server/`. This configuration matches it:

```swift
let config = try AuthConfig(
    baseURL: serverURL,
    endpoints: .vaporServer,
    requestBodies: .vaporServer
)
let client = AuthClient(config: config, networkClient: URLSessionNetworkClient.isolated())
let profile = try await client.fetchUserProfile(token: token)
```

Email verification is still a mismatch: the server expects `GET auth/verify-email/:token` and the client posts a body.

## Upgrading to Latest Version

### From Version 1.x to 2.x

#### New JWT Parsing

Add JWT parsing to your existing code:

```swift
// Check if token is JWT and extract claims
if let token = authManager.currentToken, token.isJWT {
    // Get user ID without API call
    let userId = token.jwtSubject

    // Check expiration locally
    if token.isJWTExpired(buffer: 300) {
        try await authManager.refreshToken()
    }

    // Access custom claims
    if let role: String = token.getJWTClaim("role", as: String.self) {
        updateUIForRole(role)
    }
}
```

#### New Convenience Methods

Replace manual authenticated requests:

**Before:**
```swift
var request = URLRequest(url: URL(string: "\(baseURL)/users")!)
request.setValue("Bearer \(token.accessToken)", forHTTPHeaderField: "Authorization")
request.setValue("application/json", forHTTPHeaderField: "Content-Type")

let (data, _) = try await URLSession.shared.data(for: request)
let users = try JSONDecoder().decode([User].self, from: data)
```

**After:**
```swift
let users: [User] = try await authManager.get("/users")
```

#### Enhanced Error Handling

Update error handling for new error types:

```swift
do {
    try await authManager.login(credentials: credentials)
} catch AuthError.accountLockedWithDetails(let details) {
    // New detailed lock information
    if let timeUntilUnlock = details.timeUntilUnlock {
        showMessage("Try again in \(Int(timeUntilUnlock / 60)) minutes")
    }
} catch AuthError.unprocessableEntity(let errors) {
    // New validation error list
    showValidationErrors(errors)
} catch {
    // Existing error handling
}
```

#### Response Mapping Configuration

If your API has non-standard response format:

```swift
// Configure mapping for your API structure
let mapping = ResponseMappingConfiguration(
    accessTokenPath: "data.token",
    refreshTokenPath: "data.refresh",
    expiresInPath: "data.expires"
)

let config = AuthConfig(
    baseURL: URL(string: "https://api.example.com")!,
    endpoints: .default,
    responseMapping: mapping
)
```

## New Capabilities

### 1. JWT Parsing (Zero Dependencies)

Extract information from JWT tokens without external libraries:

```swift
let components = try JWTParser.parse(token.accessToken)

// Access standard claims
print("Subject: \(components.subject ?? "unknown")")
print("Expires: \(components.expirationDate ?? Date())")
print("Is expired: \(components.isExpired)")

// Access any claim
let customValue = components.payload["custom_claim"]
```

### 2. Flexible Response Mapping

Work with any API response structure using dot-notation paths:

```swift
// Your API returns: {"result": {"auth": {"jwt": "..."}}}
let mapping = ResponseMappingConfiguration(
    accessTokenPath: "result.auth.jwt"
)
```

### 3. Convenience Request Methods

Make authenticated API calls with one line:

```swift
// GET
let user: User = try await authManager.get("/users/me")

// POST
let newItem: Item = try await authManager.post("/items", body: createRequest)

// PUT, PATCH, DELETE
let updated: Item = try await authManager.put("/items/\(id)", body: updateRequest)
let patched: Item = try await authManager.patch("/items/\(id)", body: patchRequest)
let result: DeleteResponse = try await authManager.delete("/items/\(id)")
```

### 4. Authenticated Request Builder

Build complex requests with fluent API:

```swift
let response: Response = try await authManager.authenticatedRequest("/api/search")
    .method(.post)
    .header("X-Custom", "value")
    .body(searchRequest)
    .execute()
```

### 5. Enhanced Error Types

Handle specific HTTP errors with full context:

```swift
switch error {
case .forbidden(let message):       // 403
case .notFound(let message):        // 404
case .conflict(let message):        // 409
case .unprocessableEntity(let errors): // 422 with field errors
case .rateLimited(let retryAfter):  // 429 with retry delay
case .accountLockedWithDetails(let details): // Structured lock info
default: break
}

// Check error properties
error.httpStatusCode  // HTTP status code (401, 403, etc.)
error.isRecoverable   // Can retry this error?
error.retryDelay      // Suggested retry delay
```

### 6. URLProtocol Integration

Intercept all URLSession requests for automatic authentication:

```swift
// Register the protocol
URLProtocol.registerClass(AuthURLProtocol.self)

// Configure the shared instance
AuthURLProtocol.configure(
    authManager: authManager,
    protectedHosts: ["api.example.com"]
)

// All URLSession requests to protected hosts are now authenticated
let (data, _) = try await URLSession.shared.data(from: protectedURL)
```

## Breaking Changes

### Version 2.0

1. **Minimum iOS version raised to iOS 13** (was iOS 11)
   - Required for Combine and async/await support

2. **AuthConfig initializer changed**
   - `baseURL` is now `URL` instead of `String`
   - Added required `endpoints` parameter

3. **Callback-based methods removed**
   - Use async/await versions instead
   - Wrap in Task {} for backwards compatibility if needed

4. **AuthError enum expanded**
   - New cases added: `forbidden`, `notFound`, `conflict`, `unprocessableEntity`, `accountLockedWithDetails`
   - Update switch statements to handle new cases or add `default`

### Migration Checklist

- [ ] Update minimum deployment target to iOS 13+ / macOS 10.15+
- [ ] Update AuthConfig initialization with URL and endpoints
- [ ] Convert callback-based code to async/await
- [ ] Update error handling for new AuthError cases
- [ ] Consider adopting new features (JWT parsing, convenience methods)
- [ ] Test with your API to verify response mapping works

## Getting Help

- [API Reference](docs/API_REFERENCE.md)
- [Examples](docs/EXAMPLES.md)
- [Getting Started Guide](docs/GETTING_STARTED.md)
- [GitHub Issues](https://github.com/your-repo/AuthKit.swift/issues)
