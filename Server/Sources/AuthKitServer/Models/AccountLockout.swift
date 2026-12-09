import Foundation

/// Account lockout configuration and logic
public struct AccountLockout: Sendable, Equatable {
    /// Maximum failed attempts before lockout
    public let maxFailedAttempts: Int
    /// Duration of lockout in seconds
    public let lockoutDuration: TimeInterval

    public init(
        maxFailedAttempts: Int = 5,
        lockoutDuration: TimeInterval = 30 * 60  // 30 minutes
    ) {
        self.maxFailedAttempts = maxFailedAttempts
        self.lockoutDuration = lockoutDuration
    }

    /// Check if account should be locked based on failed attempts
    /// - Parameter failedAttempts: Current number of failed attempts
    /// - Returns: True if the account should be locked
    public func shouldLock(failedAttempts: Int) -> Bool {
        failedAttempts >= maxFailedAttempts
    }

    /// Calculate lockout expiration time
    /// - Parameter date: The starting date (default: now)
    /// - Returns: The date when lockout expires
    public func lockoutExpiresAt(from date: Date = Date()) -> Date {
        date.addingTimeInterval(lockoutDuration)
    }

    /// Check if lockout is still active
    /// - Parameter lockedUntil: The lockout expiration timestamp
    /// - Returns: True if still locked
    public func isLocked(lockedUntil: Date?) -> Bool {
        guard let lockedUntil = lockedUntil else { return false }
        return lockedUntil > Date()
    }

    /// Calculate remaining lockout time in seconds
    /// - Parameter lockedUntil: The lockout expiration timestamp
    /// - Returns: Remaining seconds (0 if not locked)
    public func remainingLockoutTime(lockedUntil: Date?) -> TimeInterval {
        guard let lockedUntil = lockedUntil else { return 0 }
        return max(0, lockedUntil.timeIntervalSinceNow)
    }

    /// Default lockout settings (5 attempts, 30 minute lockout)
    public static let `default` = AccountLockout()

    /// Strict lockout (3 attempts, 1 hour lockout)
    public static let strict = AccountLockout(
        maxFailedAttempts: 3,
        lockoutDuration: 60 * 60
    )
}
