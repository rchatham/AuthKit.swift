import Foundation

/// Protocol for JWT token operations
public protocol TokenService: Sendable {
    /// Generate an access token for a user
    /// - Parameters:
    ///   - userId: The user's unique identifier
    ///   - email: The user's email address
    ///   - isAdmin: Whether the user has admin privileges
    /// - Returns: The generated JWT token string
    func generateAccessToken(
        userId: String,
        email: String,
        isAdmin: Bool
    ) async throws -> String

    /// Verify and decode an access token
    /// - Parameter token: The JWT token to verify
    /// - Returns: The decoded token payload
    func verify(_ token: String) async throws -> TokenPayload
}

/// Errors that can occur during token operations
public enum TokenServiceError: Error, Sendable {
    case tokenGenerationFailed(String)
    case tokenVerificationFailed(String)
    case tokenExpired
    case invalidToken
}
