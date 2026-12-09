import Foundation

/// Protocol defining the requirements for a user in the authentication system
public protocol AuthUser {
    /// The type of the user's unique identifier
    associatedtype UserID: Codable & Hashable & Sendable

    /// Unique identifier for the user
    var authUserId: UserID? { get }

    /// User's email address (also used as username)
    var email: String { get }

    /// Hashed password
    var passwordHash: String { get }

    /// Whether the user has admin privileges
    var isAdmin: Bool { get }

    /// Whether the user's email has been verified
    var isEmailVerified: Bool { get }

    /// Number of consecutive failed login attempts
    var failedLoginAttempts: Int { get set }

    /// Timestamp when the account lockout expires (nil if not locked)
    var lockedUntil: Date? { get set }
}

/// Extension providing default lockout behavior
extension AuthUser {
    /// Check if the account is currently locked
    /// - Parameter config: The server configuration with lockout settings
    /// - Returns: True if the account is locked
    public func isLocked(using config: AuthServerConfig = .default) -> Bool {
        config.lockout.isLocked(lockedUntil: lockedUntil)
    }
}
