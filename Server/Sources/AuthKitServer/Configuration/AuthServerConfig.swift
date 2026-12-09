import Foundation

/// Server-side authentication configuration
public struct AuthServerConfig: Sendable, Equatable {
    /// Access token lifetime in seconds (default: 15 minutes)
    public let accessTokenLifetime: TimeInterval

    /// Refresh token lifetime in seconds (default: 30 days)
    public let refreshTokenLifetime: TimeInterval

    /// Email verification token lifetime in seconds (default: 24 hours)
    public let emailVerificationTokenLifetime: TimeInterval

    /// Password reset token lifetime in seconds (default: 1 hour)
    public let passwordResetTokenLifetime: TimeInterval

    /// Account lockout settings
    public let lockout: AccountLockout

    /// Password validation rules
    public let passwordValidator: PasswordValidator

    /// Whether to rotate refresh tokens on use
    public let rotateRefreshTokens: Bool

    public init(
        accessTokenLifetime: TimeInterval = 15 * 60,            // 15 minutes
        refreshTokenLifetime: TimeInterval = 30 * 24 * 60 * 60, // 30 days
        emailVerificationTokenLifetime: TimeInterval = 24 * 60 * 60, // 24 hours
        passwordResetTokenLifetime: TimeInterval = 60 * 60,     // 1 hour
        lockout: AccountLockout = .default,
        passwordValidator: PasswordValidator = .default,
        rotateRefreshTokens: Bool = false
    ) {
        self.accessTokenLifetime = accessTokenLifetime
        self.refreshTokenLifetime = refreshTokenLifetime
        self.emailVerificationTokenLifetime = emailVerificationTokenLifetime
        self.passwordResetTokenLifetime = passwordResetTokenLifetime
        self.lockout = lockout
        self.passwordValidator = passwordValidator
        self.rotateRefreshTokens = rotateRefreshTokens
    }

    /// Default configuration
    public static let `default` = AuthServerConfig()

    /// Strict security configuration
    public static let strict = AuthServerConfig(
        accessTokenLifetime: 5 * 60,     // 5 minutes
        refreshTokenLifetime: 7 * 24 * 60 * 60, // 7 days
        emailVerificationTokenLifetime: 1 * 60 * 60, // 1 hour
        passwordResetTokenLifetime: 15 * 60, // 15 minutes
        lockout: .strict,
        passwordValidator: .strict,
        rotateRefreshTokens: true
    )

    /// Access token lifetime as integer seconds (for JWT exp claim)
    public var accessTokenLifetimeSeconds: Int {
        Int(accessTokenLifetime)
    }

    /// Refresh token expiration date from now
    public func refreshTokenExpiresAt(from date: Date = Date()) -> Date {
        date.addingTimeInterval(refreshTokenLifetime)
    }

    /// Email verification token expiration date from now
    public func emailVerificationExpiresAt(from date: Date = Date()) -> Date {
        date.addingTimeInterval(emailVerificationTokenLifetime)
    }

    /// Password reset token expiration date from now
    public func passwordResetExpiresAt(from date: Date = Date()) -> Date {
        date.addingTimeInterval(passwordResetTokenLifetime)
    }
}
