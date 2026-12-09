# Session-bound credentials

Capture `await manager.credentialSnapshot()` on the main actor when dispatching a request. Keep that value with the request; never reconstruct its identity from token text, authentication observers, or a later read of `currentToken`.

```swift
@MainActor
func recover(_ manager: AuthManager, rejected: AuthCredentialSnapshot) async throws {
    switch try await manager.refreshToken(ifCurrentCredentialMatches: rejected) {
    case .refreshed(let replacement):
        // Equality includes the opaque revision. Dispatch a single retry with
        // replacement.authorizationHeader immediately after this check.
        guard manager.credentialSnapshot() == replacement else { return }
    case .stale, .busy:
        // Do not retry, log out, or treat this as a refresh failure.
        return
    }
}
```

`AuthSessionIdentity` is an immutable, manager-bound value. `AuthCredentialSnapshot` contains the access token, authorization header, lineage, and an opaque SDK revision. Snapshot equality compares the complete credential, including the private revision, so callers can check freshness without exposing or reconstructing it. Neither is persistable/Codable nor retains the manager. Descriptions are redacted; the explicitly exposed token/header must still be treated as secrets.

`credentialSnapshot()` is synchronous and returns nil while a transition/publication is underway or no session lineage exists. Login, registration, logout, validation cleanup and token-bearing verification invalidate the old lineage before replacement work suspends. Stored-token loading creates new lineage even for identical stored credentials. Failed replacements cannot restore the old identity. Ordinary refresh preserves lineage but changes revision even if the server returns identical bearer text.

Conditional refresh returns `.refreshed(snapshot)`, `.stale`, or `.busy`. It checks the captured manager, lineage, revision and bearer before selecting or joining single-flight work, and rechecks its own result after waiting. Only still-current results can succeed; unrelated replacement success/failure is never inherited. Matching refresh failures still clean up the matching session and throw. Cancellation throws and does not cancel another caller's shared refresh.

Conditional logout returns `.loggedOut`, `.stale`, or `.busy`. It compares the full captured credential after acquiring the transition boundary. A queued old response cannot delete a replacement session with identical bearer text. Merely queuing, cancellation before acquisition, and stale/busy rejection never invalidate identity. Once matching logout begins, existing local cleanup/remote logout ordering and error propagation apply.

The legacy token-only APIs remain available. Conditional token-only logout returns false immediately while busy. **Token-only calls cannot distinguish same-token replacement sessions**; migrate callers that require this guarantee. No binary ABI compatibility claim is made.

## Settled readiness observation

`@MainActor credentialReadiness` is synchronous and returns `AuthCredentialReadiness`: `.settling`, `.unauthenticated`, or `.authenticated(AuthSessionIdentity)`. Register with `credentialReadinessDidChange` **before** explicitly reconciling current readiness. The read-only `AnyPublisher<Void, Never>` has no initial replay and carries no tokens or identity payload; a signal is not request authority.

Readiness covers eligible startup even before its task starts, transition ownership and queued handoff, state-store publication, and refresh publication/finalization. Superseded startup cannot hide a newer login. `.settling` is not sign-in-required. Only settled authenticated readiness permits public snapshot capture; keep full snapshot checks for dispatch/retry/logout.

Signals are deferred until critical publication/transition and refresh bookkeeping completes. Transient settling changes may coalesce into a single final invalidation, including a same-identity refresh. Callbacks run outside those barriers, nested delivery is coalesced, and consumers must reread **current** readiness and snapshot rather than rely on a prior event or identity. Independently check readiness at request selection even when observer reconciliation is deferred. No delay, yield or polling is needed to register and reconcile an already-ready manager.

Ordinary refresh HTTP/storage preparation retains the still-current old credential. Once refresh publication or failure cleanup begins, public capture closes until the operation task has actually completed and an ID-guarded finalizer detaches it. The successful receipt is recorded first using private internal capture. Existing waiters retain that receipt and recheck its full authority; a late old waiter cannot detach a newer operation selected by an observer. Cancelling a waiter still joins/finalizes shared work before surfacing cancellation.

## Session-scoped 401 recovery

`SessionScopedAuthorizer` is the one implementation of 401 recovery. `AuthManager`'s convenience requests, `createAuthenticatedURLSession()` and `createInterceptedURLSession()` all use it, and an app can use it directly for requests it sends through its own stack.

```swift
let authorizer = SessionScopedAuthorizer(authority: authManager)
let (data, response) = try await authorizer.perform(request) { request in
    try await session.data(for: request)
}
```

The credential is captured at dispatch and travels with the request. When a 401 comes back, the decision depends only on how the rejected credential relates to the session's current one:

| Rejected credential is… | What happens | Error if it stops there |
|---|---|---|
| the current one, refreshable, first attempt | refresh that session, retry once with the result | |
| the current one, on the retry | end that session | `tokenExpired` |
| the current one, with no refresh token | end that session | `tokenExpired` |
| the current one, and the refresh fails | the session is already cleared | `tokenExpired` |
| an older revision of the same session | retry once with the current credential; no refresh | |
| from a session that has been replaced | nothing | `unauthorized` |
| anything, while the session is settling or signed out | nothing | `unauthorized` |
| anything, for a non-replayable request | nothing | `unauthorized` |

`noToken` means there was no settled session when the request was dispatched. Errors thrown by the caller's own attempt or dispatch check, and `CancellationError`, pass through unchanged.

The whole table is one pure function, `UnauthorizedRecovery.decide`, in `Sources/AuthKit/Network/SessionScopedAuthorizer.swift`.

### Replay guard

Pass an `AuthRequestReplayGuard` and call `markNonReplayable()` as soon as any effect of the request has escaped: the first streamed chunk reached the user, or a tool ran. From then on the request is never sent again, and its 401 never refreshes or ends the session, because a rejected credential can no longer be told from a failure partway through.

A request passed to `perform` that already carries its own `Authorization` header (matched case-insensitively, even with identical text) is sent as written and treated as non-replayable.

### Dispatch check

`validateDispatch` is an app-level check that runs before every dispatch and after every suspension. Throw from it to abandon the request, for example when the user switched environment or turned authentication off. The error reaches the caller unchanged, and no refresh, retry or logout follows.

### Ending the session

A final rejection ends the session by default. Pass `Options(endsSessionOnFinalRejection: false)` to report `unauthorized` and leave the session in place instead. A failed refresh still ends the session, because `AuthManager` clears a session whose refresh fails.

### Building blocks

Callers that cannot hand their request to `perform` or `execute` can use the pieces: `captureCredential()` when building the request, `validateBeforeDispatch(_:)` immediately before sending, and `recoverFromUnauthorized(rejected:isRetry:replayGuard:)` on a 401. The last returns the credential to retry with, or throws.

### Authority

The authorizer talks to an `AuthCredentialAuthority`, which `AuthManager` conforms to. An app that binds a manager to an environment can conform a wrapper that adds its own checks. Snapshots can only be minted by an `AuthManager`, so tests use a real manager built from `InMemoryTokenStorage` and `AuthKitTesting.ScriptedAuthClient`.

## Authenticated convenience requests

`AuthManager.get`, `post` and the related helpers capture the credential when the request is built and recover through the authorizer, so the table above applies. Header overrides, methods, bodies, ISO-8601 decoding and empty responses are retained. A non-401 HTTP response on the single retry is returned without a second status classification.

## URLSession wrappers

`AuthenticatedURLSession` and `InterceptedURLSession` created by an `AuthManager` refresh only the session a rejected request was sent for and retry once, as the table describes, with two differences. They return the final response, even a 401, instead of throwing. And they never end the session on a final 401: a wrapper can be pointed at any host, and a host that keeps answering 401 must not be able to sign the user out. A request that already has an `Authorization` header is sent unchanged and never recovered. An `InterceptedURLSession` built with a custom interceptor retries at most `maxRetryCount` times (default 1).

The same caution applies when you use the authorizer directly for hosts other than your own API: pass `Options(endsSessionOnFinalRejection: false)` for requests to servers whose 401 should not end the session.

`createRequestInterceptor()`, `registerAdvancedURLProtocol()` and `createAuthenticatedConfiguration()` cannot carry a snapshot with the request. They refresh only when the bearer the request was sent with is still the current one. **Bearer text cannot distinguish a replacement session that holds an identical token**; use the authorizer where that guarantee matters.

## Adapter migration

Carry snapshots from dispatch through conditional refresh and logout, or let `SessionScopedAuthorizer` do it. Model busy distinctly from genuine failure; propagate cancellation; use only the returned snapshot for retry. Do not fall back to observer-based identity reconstruction or bearer-only logout. Applications keep their own direct-provider and authentication-disabled policies, and express them through `validateDispatch`.

## Verification

Focused memory-only test sources accompany this change. They inject client, storage and request transport explicitly; no preferences, default client, Keychain or URLSession is used by those fixtures.

Verified 2026-11-10 with Swift 6.4 (Xcode, macOS 27.2, arm64):

```bash
swift build --build-tests
swift test --skip TestServerIntegrationTests --skip AuthKitServerCompatibilityTests          # 255 tests at 99e0a3e, 0 failures
swift test --parallel --skip TestServerIntegrationTests --skip AuthKitServerCompatibilityTests
xcodebuild -scheme AuthKit -destination 'generic/platform=iOS Simulator' build                # also watchOS and tvOS Simulator
xcodebuild -scheme AuthKitUI -destination 'generic/platform=iOS Simulator' build
```

Known issues, both predating the session-identity change:

- `AuthManagerActorBackedTests/testCancelledRefreshWaiterDoesNotCancelSharedRefresh` hung once in three full `--parallel` runs. It did not hang in 180 isolated runs under load.
- AuthKitUI does not compile for watchOS or tvOS, because `ForgotPasswordView` uses `systemBackground`. Core `AuthKit` builds on both platforms.
