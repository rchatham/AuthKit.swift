import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Sends one prepared request and returns the raw response.
///
/// `AuthManager` and ``SessionScopedAuthorizer`` call it on the main actor
/// immediately after checking that the request's credential is still current.
public typealias AuthRequestTransport = @MainActor (URLRequest) async throws -> (Data, URLResponse)

/// The session operations a request needs to authorize itself and to recover from a 401.
///
/// `AuthManager` conforms. An app that keeps several managers, or binds a
/// manager to an environment, can conform a wrapper and add its own checks,
/// such as refusing a manager that is no longer the active one.
///
/// A snapshot can only be minted by an `AuthManager`, so test doubles wrap a
/// real manager built from in-memory parts instead of faking these calls.
@MainActor
public protocol AuthCredentialAuthority: AnyObject {
    /// Whether a settled session exists right now.
    var credentialReadiness: AuthCredentialReadiness { get }

    /// Captures the current request authority, or nil while settling or signed out.
    func credentialSnapshot() -> AuthCredentialSnapshot?

    /// Refreshes only the session `expected` was captured from.
    func refreshToken(
        ifCurrentCredentialMatches expected: AuthCredentialSnapshot
    ) async throws -> AuthCredentialRefreshResult

    /// Logs out only the session `expected` was captured from.
    func logout(
        ifCurrentCredentialMatches expected: AuthCredentialSnapshot
    ) async throws -> AuthCredentialLogoutResult
}

@available(iOS 13.0, macOS 10.15, *)
extension AuthManager: AuthCredentialAuthority {}
