import Combine
import Foundation

/// Opaque, process-local identity of one session in one manager.
public struct AuthSessionIdentity: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    private let managerNonce: UUID
    private let sessionNonce: UUID

    fileprivate init(managerNonce: UUID) {
        self.managerNonce = managerNonce
        self.sessionNonce = UUID()
    }

    /// A redacted representation; never includes identity nonces.
    public var description: String { "AuthSessionIdentity(<redacted>)" }
    /// A redacted debug representation.
    public var debugDescription: String { description }
}

/// Immutable request authority. Keep with the request; do not persist or log credentials.
public struct AuthCredentialSnapshot: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    /// The access token captured atomically with session identity and revision.
    public let accessToken: String
    /// The complete authorization header captured with the access token.
    public let authorizationHeader: String
    /// The manager-bound session lineage, preserved across ordinary refresh.
    public let sessionIdentity: AuthSessionIdentity
    /// Whether the session held a refresh token when this snapshot was captured.
    public let isRefreshable: Bool
    fileprivate let revision: UUID

    fileprivate init(token: AuthToken, sessionIdentity: AuthSessionIdentity, revision: UUID) {
        accessToken = token.accessToken
        authorizationHeader = token.authorizationHeader
        isRefreshable = token.refreshToken != nil
        self.sessionIdentity = sessionIdentity
        self.revision = revision
    }

    /// A redacted representation; never includes credentials or identity nonces.
    public var description: String { "AuthCredentialSnapshot(<redacted>)" }
    /// A redacted debug representation.
    public var debugDescription: String { description }
}

/// Outcome of a refresh selected using captured request authority.
public enum AuthCredentialRefreshResult: Sendable {
    /// The still-current result of the matching single-flight refresh.
    case refreshed(AuthCredentialSnapshot)
    /// The captured authority or completed operation has been superseded.
    case stale
    /// An authentication transition or publication prevents safe selection.
    case busy
}

/// Outcome of a logout selected using captured request authority.
public enum AuthCredentialLogoutResult: Sendable {
    /// Matching local cleanup and remote logout completed.
    case loggedOut
    /// The captured authority no longer matches; nothing was changed.
    case stale
    /// Publication prevents safe selection; nothing was changed.
    case busy
}

/// Settled credential availability. Identity is lineage, never request authority.
public enum AuthCredentialReadiness: Equatable, Sendable {
    /// Startup, transition, or publication bookkeeping is not yet complete.
    case settling
    /// No authoritative session is available and no settlement is pending.
    case unauthenticated
    /// A settled session; capture a fresh snapshot before authorizing a request.
    case authenticated(AuthSessionIdentity)
}

public enum AuthState {
    case unauthenticated
    case authenticated(AuthToken)
    case loading
}

extension AuthState: CustomStringConvertible, CustomDebugStringConvertible {
    /// The case name only; an authenticated state never prints its token.
    public var description: String {
        switch self {
        case .unauthenticated: return "unauthenticated"
        case .authenticated: return "authenticated(<redacted>)"
        case .loading: return "loading"
        }
    }

    public var debugDescription: String { description }
}

func authManagerErrorType(_ error: Error) -> String {
    String(reflecting: type(of: error))
}

private struct AuthManagerSnapshot {
    let authState: AuthState
    let emailVerificationRequired: Bool
}

@available(iOS 13.0, macOS 10.15, *)
private struct RefreshOperation {
    let id: UUID
    let source: AuthCredentialSnapshot
    let receipt: RefreshReceipt
    let task: Task<Void, Error>
}

@MainActor
private final class RefreshReceipt {
    var refreshed: AuthCredentialSnapshot?
    // HTTP preparation alone does not hide the still-current old credential.
    // Only a post-task join may lift the publication/cleanup barrier.
    var publicationPending = false
    // Own failure cleanup removes identity. Its generation distinguishes that
    // removal from an external replacement, which must not inherit the error.
    var failureGeneration: UInt?
}

private struct AuthenticationTransitionWaiter {
    let id: UUID
    let continuation: CheckedContinuation<Void, Error>
}

private actor AuthStateStore {
    private var snapshot = AuthManagerSnapshot(
        authState: .unauthenticated,
        emailVerificationRequired: false
    )

    func update(authState: AuthState, emailVerificationRequired: Bool) {
        snapshot = AuthManagerSnapshot(
            authState: authState,
            emailVerificationRequired: emailVerificationRequired
        )
    }

    func snapshotValue() -> AuthManagerSnapshot {
        snapshot
    }

    func currentAccessToken() -> String? {
        if case .authenticated(let token) = snapshot.authState {
            return token.accessToken
        }
        return nil
    }
}

@available(iOS 13.0, macOS 10.15, *)
public final class AuthManager: ObservableObject {
    @Published public private(set) var authState: AuthState = .unauthenticated
    @Published public private(set) var emailVerificationRequired: Bool = false

    private let client: AuthClientProtocol
    private let storage: TokenStorage
    /// Receives AuthKit's diagnostic messages for this manager.
    ///
    /// Messages name operations and error types only; they never contain tokens,
    /// credentials or raw error descriptions.
    public let logger: any AuthLogger
    private let stateStore = AuthStateStore()
    private let managerNonce = UUID()
    @MainActor private var sessionIdentity: AuthSessionIdentity?
    @MainActor private var credentialRevision: UUID?
    @MainActor private var publicationDepth = 0
    private var initialTokenLoadTask: Task<Void, Never>?
    // Captured before startup can run. A replacement supersedes generation zero.
    @MainActor private var initialTokenLoadPending = true
    @MainActor private let initialTokenLoadGeneration: UInt = 0
    @MainActor private let readinessSubject = PassthroughSubject<Void, Never>()
    @MainActor private var observedReadiness: AuthCredentialReadiness = .settling
    @MainActor private var readinessNotificationPending = false
    @MainActor private var deliveringReadiness = false

    // Memory-test suspension seam, nil in production; never a fake ready event.
    @MainActor var readinessTestHook: (@MainActor (ReadinessTestPhase) async -> Void)?
    enum ReadinessTestPhase {
        case initialLoadBeforeAcquisition
        case publicationBeforeStore
        case refreshBeforeTaskCompletion
        case refreshAfterTaskCompletion
    }
    let requestTransport: AuthRequestTransport
    @MainActor private var authenticationGeneration: UInt = 0
    @MainActor private var authenticationTransitionLocked = false
    @MainActor private var authenticationTransitionWaiters: [AuthenticationTransitionWaiter] = []
    @MainActor private var refreshOperation: RefreshOperation?

    /// Creates a manager and starts loading any stored token.
    ///
    /// Convenience requests (`get`, `post` and so on) are sent with `URLSession.shared`.
    /// - Parameters:
    ///   - client: Performs the auth requests.
    ///   - storage: Persists the token between launches.
    ///   - logger: Receives diagnostic messages. Defaults to the unified logging system.
    public convenience init(
        client: AuthClientProtocol,
        storage: TokenStorage = KeychainTokenStorage(),
        logger: any AuthLogger = SystemAuthLogger()
    ) {
        self.init(client: client, storage: storage, session: .shared, logger: logger)
    }

    /// Creates a manager whose convenience requests are sent with `session`.
    /// - Parameters:
    ///   - client: Performs the auth requests.
    ///   - storage: Persists the token between launches.
    ///   - session: Sends the convenience requests (`get`, `post` and so on).
    ///   - logger: Receives diagnostic messages. Defaults to the unified logging system.
    public convenience init(
        client: AuthClientProtocol,
        storage: TokenStorage,
        session: URLSession,
        logger: any AuthLogger = SystemAuthLogger()
    ) {
        self.init(
            client: client,
            storage: storage,
            requestTransport: { request in
                try await session.compatibleData(for: request)
            },
            logger: logger
        )
    }

    /// Creates a manager whose convenience requests are sent through `requestTransport`.
    ///
    /// Nothing in this initializer has a default, so it never reaches for the
    /// Keychain or `URLSession.shared`. Use it for tests and for apps that route
    /// requests through their own stack.
    /// - Parameters:
    ///   - client: Performs the auth requests.
    ///   - storage: Persists the token between launches.
    ///   - requestTransport: Sends the convenience requests (`get`, `post` and so on).
    ///   - logger: Receives diagnostic messages. Defaults to the unified logging system.
    public init(
        client: AuthClientProtocol,
        storage: TokenStorage,
        requestTransport: @escaping AuthRequestTransport,
        logger: any AuthLogger = SystemAuthLogger()
    ) {
        self.client = client
        self.storage = storage
        self.logger = logger
        self.requestTransport = requestTransport
        initialTokenLoadTask = loadStoredToken()
    }

    private func log(_ level: AuthLogLevel, _ message: String) {
        logger.log(level, category: "manager", message: message)
    }

    @MainActor
    func waitForInitialTokenLoad() async {
        await initialTokenLoadTask?.value
    }

    /// Current atomic availability; signals are invalidations, not authority.
    @MainActor
    public var credentialReadiness: AuthCredentialReadiness {
        guard publicationDepth == 0,
              !authenticationTransitionLocked,
              authenticationTransitionWaiters.isEmpty,
              !(initialTokenLoadPending && authenticationGeneration == initialTokenLoadGeneration),
              refreshOperation?.receipt.publicationPending != true else { return .settling }
        guard let snapshot = snapshotIgnoringTransition() else { return .unauthenticated }
        return .authenticated(snapshot.sessionIdentity)
    }

    /// Token-free state-change signals. Subscribe first, then explicitly reconcile
    /// `credentialReadiness`; this publisher does not replay an initial value.
    /// Transient settling changes coalesce until publication/transition bookkeeping
    /// is complete. Always reread readiness at selection, not only on signals.
    @MainActor
    public var credentialReadinessDidChange: AnyPublisher<Void, Never> {
        readinessSubject.eraseToAnyPublisher()
    }

    @MainActor
    private func reconcileReadiness() {
        let current = credentialReadiness
        if observedReadiness != current {
            observedReadiness = current
            readinessNotificationPending = true
        }
        guard !deliveringReadiness else { return }
        deliveringReadiness = true
        defer { deliveringReadiness = false }
        // Never invoke observers inside publication, transition ownership/handoff,
        // eligible startup, or refresh finalization. Remember changes (including
        // same-lineage refresh's transient settling), not cached identity payloads.
        while readinessNotificationPending, credentialReadiness != .settling {
            readinessNotificationPending = false
            readinessSubject.send(())
            let latest = credentialReadiness
            if observedReadiness != latest {
                observedReadiness = latest
                readinessNotificationPending = true
            }
        }
    }

    /// Capture current request authority without suspension.
    /// - Returns: nil during transitions/publication or without a live session.
    @MainActor
    public func credentialSnapshot() -> AuthCredentialSnapshot? {
        guard case .authenticated = credentialReadiness else { return nil }
        return snapshotIgnoringTransition()
    }

    @MainActor
    private func snapshotIgnoringTransition() -> AuthCredentialSnapshot? {
        guard let token = currentToken, let sessionIdentity, let credentialRevision else { return nil }
        return AuthCredentialSnapshot(token: token, sessionIdentity: sessionIdentity, revision: credentialRevision)
    }

    @MainActor
    func credentialMatches(_ expected: AuthCredentialSnapshot) -> Bool {
        guard let current = credentialSnapshot() else { return false }
        return sameCredential(current, expected)
    }

    @MainActor
    private func sameCredential(_ current: AuthCredentialSnapshot, _ expected: AuthCredentialSnapshot) -> Bool {
        current.sessionIdentity == expected.sessionIdentity && current.revision == expected.revision &&
            current.accessToken == expected.accessToken && current.authorizationHeader == expected.authorizationHeader
    }

    @MainActor
    private func invalidateSessionIdentity() {
        sessionIdentity = nil
        credentialRevision = nil
    }

    public var isAuthenticated: Bool {
        switch authState {
        case .authenticated:
            return true
        default:
            return false
        }
    }

    public var currentToken: AuthToken? {
        switch authState {
        case .authenticated(let token):
            return token
        default:
            return nil
        }
    }

    public func currentAccessToken() async -> String? {
        await stateStore.currentAccessToken()
    }

    public func ensureValidToken() async -> Bool {
        do {
            return try await validateCurrentToken()
        } catch {
            return false
        }
    }

    public func validAccessToken() async -> String? {
        let isValid = await ensureValidToken()
        guard isValid else { return nil }
        return await stateStore.currentAccessToken()
    }

    /// Returns request authority for a session that has just been checked.
    ///
    /// Unlike ``validAccessToken()``, which returns nil for every failure, this
    /// tells "nobody is signed in" apart from "the session did not survive
    /// validation", so a caller can prompt for sign-in in one case and report an
    /// expired session in the other.
    ///
    /// - Parameter forceServerValidation: Ask the server even when the token is not locally expired.
    /// - Returns: A snapshot of the validated, settled session.
    /// - Throws: ``AuthError/noToken`` when there is no settled session;
    ///   ``AuthError/tokenExpired`` when the session is invalid or cannot be
    ///   validated; `CancellationError` when cancelled.
    @MainActor
    public func validCredential(forceServerValidation: Bool = false) async throws -> AuthCredentialSnapshot {
        await initialTokenLoadTask?.value
        try Task.checkCancellation()
        guard currentToken != nil else { throw AuthError.noToken }

        let isValid: Bool
        do {
            isValid = try await validateCurrentToken(forceServerValidation: forceServerValidation)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()
            log(.error, "validCredential: validation failed (\(authManagerErrorType(error)))")
            throw AuthError.tokenExpired
        }
        try Task.checkCancellation()
        guard isValid else { throw AuthError.tokenExpired }
        guard let snapshot = credentialSnapshot() else { throw AuthError.noToken }
        return snapshot
    }

    @MainActor
    public func login(credentials: AuthCredentials) async throws {
        try await beginAuthenticationTransition()
        defer { endAuthenticationTransition() }
        try Task.checkCancellation()
        invalidateSessionIdentity()
        await invalidateRefreshOperation()
        log(.debug, "login: starting")
        await updatePublishedState(authState: .loading)

        do {
            let token = try await client.login(credentials: credentials)
            log(.debug, "login: received token, storing")
            try await storage.store(token)
            log(.debug, "login: token stored")
            await updatePublishedState(authState: .authenticated(token))
            log(.debug, "login: authenticated")
        } catch {
            log(.error, "login: failed (\(authManagerErrorType(error)))")
            await updatePublishedState(authState: .unauthenticated)
            throw error
        }
    }

    @MainActor
    public func register(registration: AuthRegistration) async throws {
        try await beginAuthenticationTransition()
        defer { endAuthenticationTransition() }
        try Task.checkCancellation()
        invalidateSessionIdentity()
        await invalidateRefreshOperation()
        await updatePublishedState(authState: .loading)

        do {
            let token = try await client.register(registration: registration)
            try await storage.store(token)
            await updatePublishedState(authState: .authenticated(token))
        } catch {
            await updatePublishedState(authState: .unauthenticated)
            throw error
        }
    }

    @MainActor
    public func logout() async throws {
        _ = try await performLogout(ifCurrentAccessTokenMatches: nil)
    }

    /// Legacy bearer-only comparison. Returns false immediately while busy.
    /// Identical bearer text cannot distinguish replacement sessions; use the
    /// snapshot overload for session/revision guarantees.
    @available(*, deprecated, message: "Bearer text cannot tell a replacement session from the original. Capture credentialSnapshot() and use logout(ifCurrentCredentialMatches:).")
    @MainActor
    public func logout(ifCurrentAccessTokenMatches expectedToken: String) async throws -> Bool {
        try Task.checkCancellation()
        guard credentialReadiness != .settling else { return false }
        if case .loggedOut = try await performLogout(ifCurrentAccessTokenMatches: expectedToken) { return true }
        return false
    }

    /// Log out only the captured manager/session/revision after acquiring the transition.
    /// - Returns: stale/busy without cleanup, or loggedOut after matching cleanup.
    /// - Throws: Cancellation or a matching logout/cleanup error.
    @MainActor
    public func logout(ifCurrentCredentialMatches expected: AuthCredentialSnapshot) async throws -> AuthCredentialLogoutResult {
        try Task.checkCancellation()
        guard publicationDepth == 0, refreshOperation?.receipt.publicationPending != true else { return .busy }
        do {
            let result = try await performLogout(ifCurrentAccessTokenMatches: nil, expectedCredential: expected)
            try Task.checkCancellation()
            return result
        } catch {
            try Task.checkCancellation()
            throw error
        }
    }

    @MainActor
    private func performLogout(
        ifCurrentAccessTokenMatches expectedToken: String?,
        expectedCredential: AuthCredentialSnapshot? = nil
    ) async throws -> AuthCredentialLogoutResult {
        try await beginAuthenticationTransition()
        defer { endAuthenticationTransition() }
        try Task.checkCancellation()

        if let expectedCredential {
            guard publicationDepth == 0 else { return .busy }
            guard let current = snapshotIgnoringTransition(),
                  sameCredential(current, expectedCredential) else { return .stale }
        }
        let token = currentToken
        if let expectedToken, token?.accessToken != expectedToken {
            return .stale
        }
        invalidateSessionIdentity()
        await invalidateRefreshOperation()

        var localCleanupError: Error?
        do {
            try await storage.delete()
        } catch {
            localCleanupError = error
        }
        await updatePublishedState(authState: .unauthenticated)

        do {
            if let token {
                try await client.logout(token: token)
            }
        } catch {
            if let localCleanupError {
                log(.error, "logout: failed to delete stored token (\(authManagerErrorType(localCleanupError)))")
            }
            throw error
        }

        if let localCleanupError {
            throw localCleanupError
        }
        return .loggedOut
    }

    @MainActor
    public func refreshToken() async throws {
        _ = try await performRefresh(ifCurrentAccessTokenMatches: nil)
    }

    /// Legacy bearer-only refresh selection. Comparison and selection execute
    /// without suspension, but identical-token replacements remain ambiguous.
    /// Use the snapshot overload for manager/session/revision guarantees.
    /// - Parameter expectedToken: The access token used by the rejected request.
    /// - Returns: `false` for a stale token (no side effects); `true` after a
    ///   successful refresh, including joining an existing matching refresh.
    /// - Throws: The refresh error for a matching session, or `AuthError.noToken`
    ///   when an authentication transition prevents refresh selection.
    @available(*, deprecated, message: "Bearer text cannot tell a replacement session from the original. Capture credentialSnapshot() and use refreshToken(ifCurrentCredentialMatches:), or SessionScopedAuthorizer.")
    @MainActor
    public func refreshToken(ifCurrentAccessTokenMatches expectedToken: String) async throws -> Bool {
        try await performRefresh(ifCurrentAccessTokenMatches: expectedToken)
    }

    /// Refresh only captured request authority, without adopting a replacement session.
    /// - Returns: A still-current refreshed snapshot, stale, or busy (no cleanup).
    /// - Throws: Cancellation or the matching operation's genuine refresh failure.
    @MainActor
    public func refreshToken(ifCurrentCredentialMatches expected: AuthCredentialSnapshot) async throws -> AuthCredentialRefreshResult {
        try Task.checkCancellation()
        guard credentialReadiness != .settling else { return .busy }
        guard credentialMatches(expected) else { return .stale }
        // Matching happens before selection/joining. A completed operation can
        // still be retained briefly by another waiter; never join its old source.
        if let operation = refreshOperation, !sameCredential(operation.source, expected) {
            return .busy
        }
        let operation = try selectRefreshOperation()
        do {
            try await completedRefreshResult(operation).get()
        } catch {
            try Task.checkCancellation()
            guard !authenticationTransitionLocked else { return .busy }
            if let failureGeneration = operation.receipt.failureGeneration,
               failureGeneration == authenticationGeneration, sessionIdentity == nil {
                throw error
            }
            return .stale
        }
        try Task.checkCancellation()
        guard !authenticationTransitionLocked, publicationDepth == 0 else { return .busy }
        guard let refreshed = operation.receipt.refreshed,
              refreshed.sessionIdentity == expected.sessionIdentity,
              credentialMatches(refreshed) else { return .stale }
        return .refreshed(refreshed)
    }

    /// Refreshes only if `rejectedAccessToken` is still the current bearer.
    ///
    /// For integrations that cannot carry a snapshot with the request, such as a
    /// `URLProtocol`. Bearer text cannot tell a replacement session with an
    /// identical token from the original; prefer ``SessionScopedAuthorizer``.
    @MainActor
    func refreshSession(rejectedAccessToken: String) async throws -> Bool {
        try await performRefresh(ifCurrentAccessTokenMatches: rejectedAccessToken)
    }

    @MainActor
    private func performRefresh(ifCurrentAccessTokenMatches expectedToken: String?) async throws -> Bool {
        try Task.checkCancellation()
        if let expectedToken, currentToken?.accessToken != expectedToken { return false }
        let operation = try selectRefreshOperation()
        do {
            try await completedRefreshResult(operation).get()
        } catch {
            try Task.checkCancellation()
            throw error
        }
        try Task.checkCancellation()
        return true
    }

    @MainActor
    private func completedRefreshResult(_ operation: RefreshOperation) async -> Result<Void, Error> {
        let result = await operation.task.result
        await readinessTestHook?(.refreshAfterTaskCompletion)
        // The task really completed. Every awaiter uses this idempotent finalizer;
        // an old waiter must never detach a newer operation selected by a callback.
        finishRefreshOperation(operation)
        return result
    }

    @MainActor
    private func finishRefreshOperation(_ operation: RefreshOperation) {
        guard refreshOperation?.id == operation.id else { return }
        refreshOperation = nil
        reconcileReadiness()
    }

    @MainActor
    private func selectRefreshOperation() throws -> RefreshOperation {
        guard credentialReadiness != .settling else { throw AuthError.noToken }
        if let refreshOperation { return refreshOperation }
        guard let source = credentialSnapshot(), let currentToken else { throw AuthError.noToken }

        let operationID = UUID()
        let receipt = RefreshReceipt()
        authenticationGeneration &+= 1
        let generation = authenticationGeneration
        let task = Task { @MainActor in
            do {
                let newToken = try await client.refreshToken(currentToken)
                guard generation == authenticationGeneration else { throw AuthError.noToken }
                try await storage.store(newToken)
                guard generation == authenticationGeneration else { throw AuthError.noToken }

                receipt.publicationPending = true
                authenticationGeneration &+= 1
                let publishedGeneration = authenticationGeneration
                await updatePublishedState(authState: .authenticated(newToken))
                if authenticationGeneration == publishedGeneration {
                    // Public capture intentionally stays closed until the actual
                    // task join; this private capture cannot authorize a request.
                    receipt.refreshed = snapshotIgnoringTransition()
                }
                await readinessTestHook?(.refreshBeforeTaskCompletion)
            } catch {
                let refreshError = error
                if generation == authenticationGeneration {
                    // Revoke authority before the failing operation's cleanup
                    // suspends. A replacement still waits for its storage work.
                    receipt.publicationPending = true
                    invalidateSessionIdentity()
                    reconcileReadiness()
                    do {
                        try await storage.delete()
                    } catch {
                        log(.error, "refreshToken: failed to delete stored token (\(authManagerErrorType(error)))")
                    }
                    if generation == authenticationGeneration {
                        authenticationGeneration &+= 1
                        receipt.failureGeneration = authenticationGeneration
                        await updatePublishedState(authState: .unauthenticated)
                    }
                }
                throw refreshError
            }
        }
        let operation = RefreshOperation(id: operationID, source: source, receipt: receipt, task: task)
        refreshOperation = operation
        return operation
    }

    @MainActor
    private func beginAuthenticationTransition() async throws {
        try Task.checkCancellation()

        if !authenticationTransitionLocked {
            authenticationTransitionLocked = true
            reconcileReadiness()
            return
        }

        let waiterID = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                } else {
                    authenticationTransitionWaiters.append(
                        AuthenticationTransitionWaiter(id: waiterID, continuation: continuation)
                    )
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.cancelAuthenticationTransitionWaiter(id: waiterID)
            }
        }
    }

    @MainActor
    private func cancelAuthenticationTransitionWaiter(id: UUID) {
        guard let index = authenticationTransitionWaiters.firstIndex(where: { $0.id == id }) else {
            return
        }

        let waiter = authenticationTransitionWaiters.remove(at: index)
        waiter.continuation.resume(throwing: CancellationError())
    }

    @MainActor
    private func endAuthenticationTransition() {
        guard !authenticationTransitionWaiters.isEmpty else {
            authenticationTransitionLocked = false
            reconcileReadiness()
            return
        }

        authenticationTransitionWaiters.removeFirst().continuation.resume()
    }

    @MainActor
    private func invalidateRefreshOperation() async {
        // Callers synchronously invalidate identity after acquisition and
        // cancellation checks, before entering this suspending cancel/join.
        authenticationGeneration &+= 1

        guard let refreshOperation else { return }
        refreshOperation.task.cancel()
        _ = await completedRefreshResult(refreshOperation)
    }

    /// Validate the current authentication token
    /// - Parameter forceServerValidation: If true, always validates with server even if token is locally valid.
    ///   If false (default), skips network call when token is known to be valid locally.
    /// - Returns: true if token is valid, false if invalid or no token exists
    ///
    /// This method uses local expiry checking with a 30-second safety buffer to reduce
    /// unnecessary network calls. When a token is known to be valid locally (not expired
    /// with buffer), the network validation is skipped unless `forceServerValidation` is true.
    ///
    /// Example:
    /// ```swift
    /// // Quick local check (no network call if token is locally valid)
    /// let isValid = try await authManager.validateCurrentToken()
    ///
    /// // Force server validation for critical operations
    /// let isServerValid = try await authManager.validateCurrentToken(forceServerValidation: true)
    /// ```
    @MainActor
    public func validateCurrentToken(forceServerValidation: Bool = false) async throws -> Bool {
        if let refreshOperation {
            do {
                try await completedRefreshResult(refreshOperation).get()
            } catch {
                return false
            }
            try Task.checkCancellation()
        }

        guard case .authenticated(let token) = authState else {
            return false
        }
        let validationGeneration = authenticationGeneration

        if token.isLocallyExpired() {
            if token.refreshToken != nil {
                do {
                    try await refreshToken()
                    return true
                } catch {
                    return false
                }
            } else {
                do {
                    let isValid = try await client.validateToken(token)
                    if !isValid {
                        await clearAuthentication(
                            ifCurrentAccessTokenMatches: token.accessToken,
                            generation: validationGeneration
                        )
                    }
                    return isValid
                } catch {
                    await clearAuthentication(
                        ifCurrentAccessTokenMatches: token.accessToken,
                        generation: validationGeneration
                    )
                    return false
                }
            }
        }

        if !forceServerValidation {
            return true
        }

        do {
            let isValid = try await client.validateToken(token)
            if !isValid {
                await clearAuthentication(
                    ifCurrentAccessTokenMatches: token.accessToken,
                    generation: validationGeneration
                )
            }
            return isValid
        } catch {
            throw error
        }
    }

    @MainActor
    private func clearAuthentication(
        ifCurrentAccessTokenMatches expectedToken: String,
        generation expectedGeneration: UInt
    ) async {
        do {
            try await beginAuthenticationTransition()
        } catch {
            log(.error, "validateCurrentToken: failed to begin authentication cleanup (\(authManagerErrorType(error)))")
            return
        }
        defer { endAuthenticationTransition() }

        guard !Task.isCancelled,
              authenticationGeneration == expectedGeneration,
              currentToken?.accessToken == expectedToken,
              refreshOperation == nil else {
            return
        }

        invalidateSessionIdentity()
        await invalidateRefreshOperation()
        do {
            try await storage.delete()
        } catch {
            log(.error, "validateCurrentToken: failed to delete stored token (\(authManagerErrorType(error)))")
        }
        await updatePublishedState(authState: .unauthenticated)
    }

    /// Automatically refresh token if it's close to expiring (within 5 minutes)
    ///
    /// This is useful for proactively refreshing tokens before they expire,
    /// especially before making important API calls.
    @MainActor
    public func refreshTokenIfNeeded() async throws {
        guard case .authenticated(let token) = authState else { return }

        if token.isLocallyExpired(buffer: 300) {
            try await refreshToken()
        }
    }

    private func loadStoredToken() -> Task<Void, Never> {
        Task { @MainActor in
            defer {
                initialTokenLoadPending = false
                reconcileReadiness()
            }
            await readinessTestHook?(.initialLoadBeforeAcquisition)
            // An obsolete startup must not acquire the lock or hide a new login.
            guard authenticationGeneration == initialTokenLoadGeneration else { return }
            do {
                try await beginAuthenticationTransition()
            } catch is CancellationError {
                return
            } catch {
                log(.error, "loadStoredToken: failed to begin (\(authManagerErrorType(error)))")
                return
            }
            defer { endAuthenticationTransition() }
            guard authenticationGeneration == initialTokenLoadGeneration, !Task.isCancelled else { return }
            invalidateSessionIdentity()

            do {
                log(.debug, "loadStoredToken: starting")
                if let token = try await storage.retrieve() {
                    log(.debug, "loadStoredToken: found a stored token")
                    await updatePublishedState(authState: .authenticated(token))
                } else {
                    log(.debug, "loadStoredToken: no stored token")
                    await updatePublishedState(authState: .unauthenticated)
                }
            } catch {
                log(.error, "loadStoredToken: failed (\(authManagerErrorType(error)))")
                await updatePublishedState(authState: .unauthenticated)
            }
        }
    }

    @MainActor
    private func updatePublishedState(
        authState: AuthState? = nil,
        emailVerificationRequired: Bool? = nil
    ) async {
        // @Published sends synchronously from willSet. Neither old-token/new-
        // revision nor partially published state may escape through a snapshot.
        publicationDepth += 1
        reconcileReadiness()
        defer {
            publicationDepth -= 1
            reconcileReadiness()
        }
        if let authState {
            switch authState {
            case .authenticated:
                if sessionIdentity == nil {
                    sessionIdentity = AuthSessionIdentity(managerNonce: managerNonce)
                }
                credentialRevision = UUID()
            case .unauthenticated, .loading:
                invalidateSessionIdentity()
            }
        }
        let nextAuthState = authState ?? self.authState
        let nextEmailVerificationRequired = emailVerificationRequired ?? self.emailVerificationRequired
        self.authState = nextAuthState
        self.emailVerificationRequired = nextEmailVerificationRequired
        await readinessTestHook?(.publicationBeforeStore)
        await stateStore.update(
            authState: nextAuthState,
            emailVerificationRequired: nextEmailVerificationRequired
        )
    }

    // MARK: - Email Verification

    @MainActor
    public func verifyEmail(token: String) async throws {
        let verificationGeneration = authenticationGeneration

        do {
            let response = try await client.verifyEmail(token: token)
            try await beginAuthenticationTransition()
            defer { endAuthenticationTransition() }
            try Task.checkCancellation()

            guard verificationGeneration == authenticationGeneration,
                  refreshOperation == nil else {
                return
            }

            if let authToken = response.token {
                invalidateSessionIdentity()
                await invalidateRefreshOperation()
                let token = AuthToken(
                    accessToken: authToken,
                    refreshToken: nil,
                    tokenType: "Bearer",
                    expiresIn: nil,
                    scope: nil,
                    userId: response.userIdentifier
                )
                try await storage.store(token)
                await updatePublishedState(
                    authState: .authenticated(token),
                    emailVerificationRequired: false
                )
            } else {
                await updatePublishedState(emailVerificationRequired: false)
            }
        } catch AuthError.emailNotVerified {
            try await beginAuthenticationTransition()
            defer { endAuthenticationTransition() }
            try Task.checkCancellation()

            if verificationGeneration == authenticationGeneration,
               refreshOperation == nil {
                await updatePublishedState(emailVerificationRequired: true)
            }
            throw AuthError.emailNotVerified
        } catch {
            throw error
        }
    }

    @MainActor
    public func resendVerificationEmail(email: String) async throws {
        _ = try await client.resendVerificationEmail(email: email)
    }

    // MARK: - Password Management

    @MainActor
    public func forgotPassword(email: String) async throws {
        _ = try await client.forgotPassword(email: email)
    }

    @MainActor
    public func resetPassword(token: String, newPassword: String) async throws {
        _ = try await client.resetPassword(token: token, newPassword: newPassword)
    }

    @MainActor
    public func changePassword(currentPassword: String, newPassword: String) async throws {
        guard case .authenticated(let token) = authState else {
            throw AuthError.noToken
        }

        _ = try await client.changePassword(token: token, currentPassword: currentPassword, newPassword: newPassword)
    }
}
