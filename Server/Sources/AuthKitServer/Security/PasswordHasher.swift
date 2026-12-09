import Foundation

/// Protocol for password hashing operations
public protocol PasswordHasher: Sendable {
    /// Hash a plaintext password
    /// - Parameter password: The plaintext password to hash
    /// - Returns: The hashed password string
    func hash(_ password: String) throws -> String

    /// Verify a plaintext password against a hash
    /// - Parameters:
    ///   - password: The plaintext password to verify
    ///   - hash: The hash to verify against
    /// - Returns: True if the password matches the hash
    func verify(_ password: String, against hash: String) throws -> Bool
}

/// Errors that can occur during password hashing
public enum PasswordHasherError: Error, Sendable {
    case hashingFailed(String)
    case verificationFailed(String)
}
