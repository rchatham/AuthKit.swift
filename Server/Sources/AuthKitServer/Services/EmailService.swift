import Foundation

/// Protocol for email sending operations
public protocol EmailServiceProtocol: Sendable {
    /// Send email verification link
    /// - Parameters:
    ///   - email: Recipient email address
    ///   - token: Verification token
    ///   - baseURL: Base URL for the verification link
    func sendVerificationEmail(
        to email: String,
        token: String,
        baseURL: URL
    ) async throws

    /// Send password reset link
    /// - Parameters:
    ///   - email: Recipient email address
    ///   - token: Reset token
    ///   - baseURL: Base URL for the reset link
    func sendPasswordResetEmail(
        to email: String,
        token: String,
        baseURL: URL
    ) async throws
}

/// Errors that can occur during email operations
public enum EmailServiceError: Error, Sendable {
    case sendFailed(String)
    case invalidEmail
    case serviceUnavailable
}
