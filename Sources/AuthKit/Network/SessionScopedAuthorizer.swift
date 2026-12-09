import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// MARK: - Replay guard

/// Records whether a request can still be sent again safely.
///
/// A request stops being replayable once any of its effects have escaped: the
/// first streamed chunk reached the user, or a tool ran. Mark the guard at that
/// moment. ``SessionScopedAuthorizer`` then never retries the request, and never
/// refreshes or ends the session on its behalf, because it can no longer tell
/// a rejected credential from a failure partway through.
public final class AuthRequestReplayGuard: @unchecked Sendable {
    private let lock = NSLock()
    private var replayable = true

    public init() {}

    /// Permanently marks the request as unsafe to send again.
    public func markNonReplayable() {
        lock.lock()
        defer { lock.unlock() }
        replayable = false
    }

    /// Whether the request can still be sent again.
    public var isReplayable: Bool {
        lock.lock()
        defer { lock.unlock() }
        return replayable
    }
}

// MARK: - Attempt result

/// What one attempt at an authorized request produced.
public enum AuthorizedAttemptResult<Value> {
    /// The request finished; the value is returned to the caller as is.
    case completed(Value)
    /// The server rejected the credential the attempt was given.
    case unauthorized
}

// MARK: - Recovery decision

/// What to do about a 401, decided from a consistent view of the session.
///
/// This is the whole policy in one pure function. It runs with no suspension
/// between reading the session and returning, so its answer describes the
/// session as it is at that instant.
enum UnauthorizedRecovery: Equatable {
    /// Report `unauthorized`. Do not retry, refresh or log out.
    case giveUp
    /// Send the request once more with this credential, which is already newer.
    case retry(with: AuthCredentialSnapshot)
    /// Refresh the rejected credential's session, then retry with the result.
    case refresh
    /// End the rejected credential's session and report `tokenExpired`.
    case endSession

    /// - Parameters:
    ///   - rejected: The credential the server refused.
    ///   - current: The session's settled credential now, or nil while settling or signed out.
    ///   - isRetry: Whether `rejected` was already a recovery attempt.
    ///   - isReplayable: Whether the request may be sent again.
    ///   - endsSession: Whether a final rejection may end the session.
    static func decide(
        rejected: AuthCredentialSnapshot,
        current: AuthCredentialSnapshot?,
        isRetry: Bool,
        isReplayable: Bool,
        endsSession: Bool
    ) -> UnauthorizedRecovery {
        // Output or tool activity has escaped: the 401 cannot be attributed safely.
        guard isReplayable else { return .giveUp }
        // Settling or signed out: another operation owns the session right now.
        guard let current else { return .giveUp }

        guard current == rejected else {
            // Stale. Same lineage with a newer revision means a concurrent request
            // already refreshed this session, so the newer credential deserves one
            // try. A different lineage is someone else's session: never touch it.
            let sameLineage = current.sessionIdentity == rejected.sessionIdentity
            return sameLineage && !isRetry ? .retry(with: current) : .giveUp
        }

        // The rejected credential is the current one, so the 401 is about this session.
        if isRetry || !rejected.isRefreshable {
            return endsSession ? .endSession : .giveUp
        }
        return .refresh
    }
}

// MARK: - Authorizer

/// Authorizes requests against one session and recovers from a 401 without
/// ever acting on a session other than the one that was rejected.
///
/// The policy, in order:
/// - The credential is captured at dispatch and travels with the request.
/// - A non-replayable request is never retried, refreshed for, or logged out.
/// - A 401 for a credential that a concurrent request already refreshed (same
///   session, newer revision) gets one retry with the newer credential.
/// - A 401 for a credential from a replaced session, or while the session is
///   settling, reports ``AuthError/unauthorized`` and changes nothing.
/// - A 401 for the current credential refreshes that session and retries once.
/// - A 401 on the retry, a failed refresh, or a 401 for a session that cannot be
///   refreshed ends that session and reports ``AuthError/tokenExpired``.
/// - Cancellation propagates, and the caller's dispatch check runs after every suspension.
///
/// ```swift
/// let authorizer = SessionScopedAuthorizer(authority: authManager)
/// let (data, response) = try await authorizer.perform(request) { request in
///     try await session.data(for: request)
/// }
/// ```
@MainActor
public final class SessionScopedAuthorizer {
    /// Tuning for the recovery policy.
    public struct Options: Sendable {
        /// Whether a final rejection ends the session and reports `tokenExpired`.
        ///
        /// When false, a final rejection reports `unauthorized` and leaves the session alone.
        public var endsSessionOnFinalRejection: Bool

        public init(endsSessionOnFinalRejection: Bool = true) {
            self.endsSessionOnFinalRejection = endsSessionOnFinalRejection
        }
    }

    /// An app-level check that the request may still be dispatched.
    ///
    /// It runs before every dispatch and after every suspension. Throw to abandon
    /// the request, for example when the user switched environment or turned
    /// authentication off. The error is rethrown to the caller unchanged.
    public typealias DispatchValidation = @MainActor () throws -> Void

    private let authority: any AuthCredentialAuthority
    private let options: Options
    private let validateDispatch: DispatchValidation
    private let logger: any AuthLogger

    /// - Parameters:
    ///   - authority: The session to authorize against, usually an `AuthManager`.
    ///   - options: Tuning for the recovery policy.
    ///   - logger: Receives recovery decisions. Messages never contain credentials.
    ///   - validateDispatch: An app-level check run before every dispatch and after every suspension.
    public init(
        authority: any AuthCredentialAuthority,
        options: Options = Options(),
        logger: any AuthLogger = SystemAuthLogger(),
        validateDispatch: @escaping DispatchValidation = {}
    ) {
        self.authority = authority
        self.options = options
        self.logger = logger
        self.validateDispatch = validateDispatch
    }

    // MARK: Building blocks

    /// Captures the credential a new request should carry.
    /// - Throws: ``AuthError/noToken`` when there is no settled session, or whatever the dispatch check throws.
    public func captureCredential() throws -> AuthCredentialSnapshot {
        try validateDispatch()
        guard let credential = authority.credentialSnapshot() else {
            throw AuthError.noToken
        }
        return credential
    }

    /// Confirms `credential` is still the session's current one.
    ///
    /// Call it immediately before sending, with no suspension in between.
    /// - Throws: ``AuthError/unauthorized`` when the credential has been superseded,
    ///   or whatever the dispatch check throws.
    public func validateBeforeDispatch(_ credential: AuthCredentialSnapshot) throws {
        try validateDispatch()
        guard authority.credentialSnapshot() == credential else {
            throw AuthError.unauthorized
        }
    }

    /// Decides what a 401 means for `rejected` and carries the decision out.
    ///
    /// - Parameters:
    ///   - rejected: The credential the server refused.
    ///   - isRetry: Whether `rejected` was itself returned by an earlier call to this method.
    ///   - replayGuard: The request's replay state.
    /// - Returns: The credential to send the request with once more.
    /// - Throws: ``AuthError/unauthorized`` when the 401 cannot be attributed to
    ///   the current session; ``AuthError/tokenExpired`` when the session was
    ///   ended; `CancellationError`; or whatever the dispatch check throws.
    public func recoverFromUnauthorized(
        rejected: AuthCredentialSnapshot,
        isRetry: Bool,
        replayGuard: AuthRequestReplayGuard
    ) async throws -> AuthCredentialSnapshot {
        try Task.checkCancellation()
        try validateDispatch()

        let decision = UnauthorizedRecovery.decide(
            rejected: rejected,
            current: authority.credentialSnapshot(),
            isRetry: isRetry,
            isReplayable: replayGuard.isReplayable,
            endsSession: options.endsSessionOnFinalRejection
        )

        switch decision {
        case .giveUp:
            log(.debug, "401 not attributable to the current session; leaving it unchanged")
            throw AuthError.unauthorized

        case .retry(let current):
            log(.debug, "401 for an already-refreshed credential; retrying with the current one")
            return current

        case .refresh:
            return try await refresh(rejected)

        case .endSession:
            try await endSession(rejected)
        }
    }

    // MARK: Complete flows

    /// Runs `attempt` with a credential, recovering from one 401.
    ///
    /// `attempt` is called at most twice. It must send the request with exactly
    /// the credential it is given and report a 401 as ``AuthorizedAttemptResult/unauthorized``.
    /// Errors it throws are rethrown unchanged.
    ///
    /// - Parameters:
    ///   - replayGuard: Mark it from inside `attempt` once output has escaped.
    ///   - attempt: Sends the request once with the given credential.
    /// - Returns: The value of the attempt that completed.
    /// - Throws: ``AuthError/noToken`` with no settled session at the start;
    ///   otherwise as ``recoverFromUnauthorized(rejected:isRetry:replayGuard:)``.
    public func execute<Value>(
        replayGuard: AuthRequestReplayGuard = AuthRequestReplayGuard(),
        attempt: @MainActor (AuthCredentialSnapshot) async throws -> AuthorizedAttemptResult<Value>
    ) async throws -> Value {
        try await execute(startingWith: nil, replayGuard: replayGuard, attempt: attempt)
    }

    /// As ``execute(replayGuard:attempt:)``, for a caller that captured the credential when it built the request.
    func execute<Value>(
        startingWith captured: AuthCredentialSnapshot?,
        replayGuard: AuthRequestReplayGuard,
        attempt: @MainActor (AuthCredentialSnapshot) async throws -> AuthorizedAttemptResult<Value>
    ) async throws -> Value {
        try Task.checkCancellation()
        var credential = try captured ?? captureCredential()
        var isRetry = false

        while true {
            // No suspension separates this check from the start of the attempt.
            try validateBeforeDispatch(credential)
            let result = try await attempt(credential)
            try Task.checkCancellation()

            switch result {
            case .completed(let value):
                return value
            case .unauthorized:
                // Recovery never returns for a retry, so this loop runs at most twice.
                credential = try await recoverFromUnauthorized(
                    rejected: credential, isRetry: isRetry, replayGuard: replayGuard)
                isRetry = true
            }
        }
    }

    /// Sends `request` with the session's credential, recovering from one 401.
    ///
    /// The `Authorization` header is set from the credential on each attempt. A
    /// request that already carries its own `Authorization` header is sent as
    /// written and treated as non-replayable: it is not this session's
    /// credential, so its 401 is reported without a refresh, retry or logout.
    ///
    /// - Returns: The response of the attempt that was not a 401, whatever its status.
    /// - Throws: ``AuthError/invalidResponse`` for a non-HTTP response; the
    ///   transport's own errors unchanged; otherwise as ``execute(replayGuard:attempt:)``.
    public func perform(
        _ request: URLRequest,
        replayGuard: AuthRequestReplayGuard = AuthRequestReplayGuard(),
        transport: AuthRequestTransport
    ) async throws -> (Data, HTTPURLResponse) {
        try await perform(request, startingWith: nil, replayGuard: replayGuard, transport: transport)
    }

    /// As ``perform(_:replayGuard:transport:)``, for a caller that captured the credential when it built the request.
    func perform(
        _ request: URLRequest,
        startingWith captured: AuthCredentialSnapshot?,
        replayGuard: AuthRequestReplayGuard,
        transport: AuthRequestTransport
    ) async throws -> (Data, HTTPURLResponse) {
        let carriesOwnAuthorization = request.value(forHTTPHeaderField: "Authorization") != nil
        if carriesOwnAuthorization {
            replayGuard.markNonReplayable()
        }

        return try await execute(startingWith: captured, replayGuard: replayGuard) { credential in
            var authorized = request
            if !carriesOwnAuthorization {
                authorized.setValue(credential.authorizationHeader, forHTTPHeaderField: "Authorization")
            }

            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await transport(authorized)
            } catch {
                try Task.checkCancellation()
                throw error
            }
            guard let http = response as? HTTPURLResponse else {
                throw AuthError.invalidResponse
            }
            return http.statusCode == 401 ? .unauthorized : .completed((data, http))
        }
    }

    // MARK: Wrapper support

    /// The session's settled credential, or nil while settling or signed out.
    var currentCredential: AuthCredentialSnapshot? {
        authority.credentialSnapshot()
    }

    /// Recovery for wrappers whose contract is to return a 401 response, not throw.
    /// - Returns: The credential to send once more, or nil when the response stands.
    /// - Throws: Only `CancellationError`.
    func credentialForRetry(
        after rejected: AuthCredentialSnapshot,
        isRetry: Bool
    ) async throws -> AuthCredentialSnapshot? {
        do {
            return try await recoverFromUnauthorized(
                rejected: rejected, isRetry: isRetry, replayGuard: AuthRequestReplayGuard())
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return nil
        }
    }

    // MARK: Recovery steps

    private func refresh(_ rejected: AuthCredentialSnapshot) async throws -> AuthCredentialSnapshot {
        let result: AuthCredentialRefreshResult
        do {
            result = try await authority.refreshToken(ifCurrentCredentialMatches: rejected)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()
            try validateDispatch()
            log(.error, "refresh of the rejected session failed (\(Self.typeName(error)))")
            // AuthManager clears the session itself when its refresh fails. An
            // authority that left the rejected credential in place is failed closed.
            if options.endsSessionOnFinalRejection, authority.credentialSnapshot() == rejected {
                try await endSession(rejected)
            }
            throw AuthError.tokenExpired
        }
        try Task.checkCancellation()
        try validateDispatch()

        switch result {
        case .refreshed(let replacement):
            log(.debug, "refreshed the rejected session; retrying once")
            return replacement
        case .stale, .busy:
            log(.debug, "session changed during refresh; leaving it unchanged")
            throw AuthError.unauthorized
        }
    }

    private func endSession(_ rejected: AuthCredentialSnapshot) async throws -> Never {
        let result: AuthCredentialLogoutResult
        do {
            result = try await authority.logout(ifCurrentCredentialMatches: rejected)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()
            // A matching logout clears local state before it contacts the server,
            // so the session is over even though the remote call failed.
            log(.error, "ended the rejected session; remote logout failed (\(Self.typeName(error)))")
            throw AuthError.tokenExpired
        }
        try Task.checkCancellation()

        switch result {
        case .loggedOut:
            log(.info, "ended the rejected session after a final 401")
            throw AuthError.tokenExpired
        case .stale, .busy:
            log(.debug, "session changed before it could be ended; leaving it unchanged")
            throw AuthError.unauthorized
        }
    }

    private func log(_ level: AuthLogLevel, _ message: String) {
        logger.log(level, category: "authorizer", message: message)
    }

    private static func typeName(_ error: Error) -> String {
        String(reflecting: type(of: error))
    }
}
