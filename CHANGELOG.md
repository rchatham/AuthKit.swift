# Changelog

Notable changes to AuthKit.swift. Versions follow the repository's tags.

## 0.3.1

No API changes.

### Added
- The MIT `LICENSE` file the README already referred to.

### Fixed
- `AuthKit.version` and the server's reported version said `0.2.0`; they now match the release.

## 0.3.0

Defaults are unchanged; the Ruby auth server preset is opt-in.

### Added
- `AuthConfig.rubyAuthServer(baseURL:)`, `AuthEndpoints.rubyAuthServer` and `AuthRequestBodyMapping.rubyAuthServer` for the Ruby/Sinatra auth server: login and refresh use the `/oauth/token` password and refresh grants, validation uses `GET /verify`, and logout uses `/logout`.
- `AuthConfig.additionalHeaders`, sent with every `AuthClient` request.
- `AuthRequestBodyMapping.loginGrantType` and `refreshGrantType`.

## 0.2.1

No library source changes.

### Fixed
- The test server configuration, the live-server test suites, the example apps and the docs use the `https://auth.reidchatham.com` root as the base URL instead of `/api`, which the server doesn't have.
- The example app keeps the test server's response mapping.

## 0.2.0

Auth hardening extracted from the Botsworth app. See [Upgrading to 0.2.0](MIGRATION_GUIDE.md#upgrading-to-020) for the behavior changes.

### Added
- `SessionScopedAuthorizer` and `AuthRequestReplayGuard`: 401 recovery that refreshes only the rejected request's session, retries once, and never retries a request whose output has escaped.
- `AuthCredentialAuthority`, `AuthManager.validCredential()`, a public transport-injecting `AuthManager` initializer, and `AuthCredentialSnapshot.isRefreshable`.
- `AuthUserProfile`, `AuthUserID` and `AuthClientProtocol.fetchUserProfile(token:)`.
- Fallback key paths and a scope path on the response mappings, tolerant default token decoding, and `ResponseParser.parseUserIdentifier` / `parseUserProfile`.
- `AuthRequestBodyMapping` with `.vaporServer`, and `AuthEndpoints.vaporServer`.
- `CredentialPolicy`, `EmailValidator`, `SignInValidation` and `RegistrationValidation`.
- `AuthLogger`, `SystemAuthLogger`, `SilentAuthLogger` and `AuthLogRedactor`.
- Default "not supported" implementations for the optional `AuthClientProtocol` methods, and `UnavailableAuthClient`.
- `InMemoryTokenStorage`, `URLSessionConfiguration.authKitIsolated()` and `URLSessionNetworkClient.isolated()`.
- The `AuthKitTesting` product: `ScriptedAuthClient`, `RecordingNetworkClient`, `RecordingAuthLogger`.
- `JWTSecretPolicy` in `AuthKitServer`, and `AuthKitServer` as a product of the root package.

### Changed
- Convenience requests end the session and throw `tokenExpired` on a final 401, and retry once when a concurrent request already refreshed the credential.
- URLSession wrappers created by `AuthManager` scope refresh to the rejected request's session, leave a caller-supplied `Authorization` header alone, and never end the session. `InterceptedURLSession` caps retries.
- `validateToken` honors a `valid` field in the response body.
- Endpoints may omit the leading slash; every configured endpoint is validated.
- AuthKitUI forms validate with `CredentialPolicy`.
- The Vapor server enforces `JWTSecretPolicy` at startup and in `validate`.
- `AuthKit.version` reports `0.2.0`.

### Fixed
- Login, register and refresh with a `ResponseMapping` bypassed the injected `NetworkClient` and its status mapping.
- `AuthViewModel`, `AuthClient`, `DebugNetworkLogger` and `LoggingInspector` printed tokens, emails, URLs or request bodies.
- A refresh response without `scope` dropped the session's scope; login dropped the user id.
- The Vapor server signed tokens with a hardcoded secret in non-production environments when `JWT_SECRET` was unset, and its compose file shipped a default secret in production mode.
- `VerifyEmailResponse` and the status responses failed to decode against AuthKit's own server.

### Deprecated
- `AuthManager.refreshToken(ifCurrentAccessTokenMatches:)` and `logout(ifCurrentAccessTokenMatches:)`.

### Known issues
- `AuthManagerActorBackedTests/testCancelledRefreshWaiterDoesNotCancelSharedRefresh` hung once in a full `--parallel` run before these changes and has not reproduced since.
- AuthKitUI does not compile for watchOS or tvOS.
- The client is not built or tested on Linux; `Dockerfile.test` refers to a `Package.linux.swift` that is not in the repository.
- Email verification against the Vapor server is still mismatched (the server expects `GET auth/verify-email/:token`).
