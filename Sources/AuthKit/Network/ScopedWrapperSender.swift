import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Sends requests for the URLSession wrappers with session-scoped 401 recovery.
///
/// The wrappers return the server's response even when it is a 401, so this
/// mirrors ``SessionScopedAuthorizer`` without throwing: it refreshes only the
/// session the rejected request was sent for, retries once, and hands back
/// whichever response is final.
///
/// Two limits keep a wrapper from doing more than its caller asked:
/// - A request that carries its own `Authorization` header is sent as written
///   and never recovered, exactly as ``SessionScopedAuthorizer/perform(_:replayGuard:transport:)``
///   treats one. It is not this session's credential, so its 401 says nothing
///   about this session.
/// - A final 401 never ends the session. A wrapper can be pointed at any host,
///   and a host that keeps answering 401 must not be able to sign the user out.
///   The authorizer is therefore built with `endsSessionOnFinalRejection: false`.
struct ScopedWrapperSender: Sendable {
    /// Builds the authorizer on the main actor, where it lives. The wrappers are
    /// created from nonisolated code, so construction is deferred to first use.
    private let makeAuthorizer: @MainActor @Sendable () -> SessionScopedAuthorizer

    /// Creates a sender for `authority` that never ends the session on a final rejection.
    init(authority: any AuthCredentialAuthority, logger: any AuthLogger) {
        makeAuthorizer = {
            SessionScopedAuthorizer(
                authority: authority,
                options: .init(endsSessionOnFinalRejection: false),
                logger: logger
            )
        }
    }

    /// - Parameters:
    ///   - retryOn401: Whether a 401 may be recovered from at all.
    ///   - carriesOwnAuthorization: Whether the caller's request already has an
    ///     `Authorization` header. Such a request is sent once, unchanged.
    ///   - send: Sends the request once with the given `Authorization` header
    ///     value, or without adding one when it is nil.
    func send<Output>(
        retryOn401: Bool,
        carriesOwnAuthorization: Bool,
        using send: (_ authorizationHeader: String?) async throws -> (Output, URLResponse)
    ) async throws -> (Output, URLResponse) {
        guard !carriesOwnAuthorization else {
            return try await send(nil)
        }

        let authorizer = await makeAuthorizer()
        let credential = await authorizer.currentCredential
        let first = try await send(credential?.authorizationHeader)
        guard retryOn401, let credential, Self.isUnauthorized(first.1) else { return first }

        guard let replacement = try await authorizer.credentialForRetry(after: credential, isRetry: false) else {
            return first
        }
        // The retry's response is final, whatever its status.
        return try await send(replacement.authorizationHeader)
    }

    private static func isUnauthorized(_ response: URLResponse) -> Bool {
        (response as? HTTPURLResponse)?.statusCode == 401
    }
}
