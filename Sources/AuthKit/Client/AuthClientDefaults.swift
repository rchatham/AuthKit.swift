import Foundation

// MARK: - Optional operations

/// Default implementations for the operations an auth backend may not offer.
///
/// A conforming client only has to implement `login`, `register`, `refreshToken`,
/// `logout` and `validateToken`. Every other requirement falls back to throwing
/// ``AuthError/configurationError(_:)`` naming the operation and the client type.
extension AuthClientProtocol {
    public func getProfile(token: AuthToken) async throws -> UserProfile {
        throw unsupported("getProfile")
    }

    public func listUsers(token: AuthToken) async throws -> [UserProfile] {
        throw unsupported("listUsers")
    }

    public func fetchUserProfile(token: AuthToken) async throws -> AuthUserProfile {
        AuthUserProfile(try await getProfile(token: token))
    }

    public func verifyEmail(token: String) async throws -> VerifyEmailResponse {
        throw unsupported("verifyEmail")
    }

    public func resendVerificationEmail(email: String) async throws -> ResendVerificationResponse {
        throw unsupported("resendVerificationEmail")
    }

    public func forgotPassword(email: String) async throws -> ForgotPasswordResponse {
        throw unsupported("forgotPassword")
    }

    public func resetPassword(token: String, newPassword: String) async throws -> ResetPasswordResponse {
        throw unsupported("resetPassword")
    }

    public func changePassword(
        token: AuthToken,
        currentPassword: String,
        newPassword: String
    ) async throws -> ChangePasswordResponse {
        throw unsupported("changePassword")
    }

    /// Builds the error thrown by the default implementations above.
    func unsupported(_ operation: String) -> AuthError {
        .configurationError("\(operation) is not supported by \(type(of: self))")
    }
}

// MARK: - Unavailable client

/// An auth client for a backend that cannot be reached or is not configured.
///
/// Every operation throws ``AuthError/configurationError(_:)`` carrying `reason`,
/// except ``logout(token:)``, which succeeds without doing anything. `AuthManager`
/// clears local credentials before it calls the client, so a no-op logout lets a
/// user sign out of a session whose backend has since become unavailable.
public struct UnavailableAuthClient: AuthClientProtocol, Sendable {
    /// The explanation carried by every thrown error.
    public let reason: String

    /// Creates a client whose operations fail with `reason`.
    public init(reason: String) {
        self.reason = reason
    }

    public func login(credentials: AuthCredentials) async throws -> AuthToken {
        throw unavailable
    }

    public func register(registration: AuthRegistration) async throws -> AuthToken {
        throw unavailable
    }

    public func refreshToken(_ token: AuthToken) async throws -> AuthToken {
        throw unavailable
    }

    public func logout(token: AuthToken) async throws {}

    public func validateToken(_ token: AuthToken) async throws -> Bool {
        throw unavailable
    }

    public func getProfile(token: AuthToken) async throws -> UserProfile {
        throw unavailable
    }

    public func listUsers(token: AuthToken) async throws -> [UserProfile] {
        throw unavailable
    }

    public func verifyEmail(token: String) async throws -> VerifyEmailResponse {
        throw unavailable
    }

    public func resendVerificationEmail(email: String) async throws -> ResendVerificationResponse {
        throw unavailable
    }

    public func forgotPassword(email: String) async throws -> ForgotPasswordResponse {
        throw unavailable
    }

    public func resetPassword(token: String, newPassword: String) async throws -> ResetPasswordResponse {
        throw unavailable
    }

    public func changePassword(
        token: AuthToken,
        currentPassword: String,
        newPassword: String
    ) async throws -> ChangePasswordResponse {
        throw unavailable
    }

    private var unavailable: AuthError { .configurationError(reason) }
}
