import Foundation

/// Result of a rate limit check
public struct RateLimitResult: Sendable, Equatable {
    /// Whether the request is allowed
    public let allowed: Bool
    /// Current number of attempts in the window
    public let currentAttempts: Int
    /// Maximum allowed attempts
    public let maxAttempts: Int
    /// When the rate limit window resets
    public let resetTime: Date

    public init(
        allowed: Bool,
        currentAttempts: Int,
        maxAttempts: Int,
        resetTime: Date
    ) {
        self.allowed = allowed
        self.currentAttempts = currentAttempts
        self.maxAttempts = maxAttempts
        self.resetTime = resetTime
    }

    /// Seconds until the rate limit resets
    public var retryAfter: TimeInterval {
        max(0, resetTime.timeIntervalSinceNow)
    }
}

/// Configuration for rate limiting
public struct RateLimitConfig: Sendable, Equatable {
    /// Maximum number of attempts allowed in the window
    public let maxAttempts: Int
    /// Duration of the rate limit window in seconds
    public let windowSeconds: TimeInterval
    /// Identifier for this rate limit (e.g., "auth", "api")
    public let endpoint: String

    public init(
        maxAttempts: Int = 5,
        windowSeconds: TimeInterval = 60,
        endpoint: String = "default"
    ) {
        self.maxAttempts = maxAttempts
        self.windowSeconds = windowSeconds
        self.endpoint = endpoint
    }

    /// Default rate limit for authentication endpoints (5 per minute)
    public static let auth = RateLimitConfig(
        maxAttempts: 5,
        windowSeconds: 60,
        endpoint: "auth"
    )

    /// Rate limit for API endpoints (100 per minute)
    public static let api = RateLimitConfig(
        maxAttempts: 100,
        windowSeconds: 60,
        endpoint: "api"
    )
}

/// Protocol for rate limiting operations
public protocol RateLimiter: Sendable {
    /// Check if a request is allowed and increment the counter
    /// - Parameters:
    ///   - identifier: Unique identifier for the requester (IP, user ID, etc.)
    ///   - config: Rate limit configuration to apply
    /// - Returns: Rate limit result indicating if request is allowed
    func check(
        identifier: String,
        config: RateLimitConfig
    ) async throws -> RateLimitResult

    /// Clean up expired rate limit entries
    /// - Parameter olderThan: Remove entries older than this date
    /// - Returns: Number of entries removed
    func cleanup(olderThan date: Date) async throws -> Int
}
