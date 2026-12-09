import Foundation

public struct AuthToken: Codable, Equatable, Sendable {
    public let accessToken: String
    public let refreshToken: String?
    public let tokenType: String
    public let expiresIn: TimeInterval?
    public let scope: String?
    public let userId: String?
    public let createdAt: Date

    public init(
        accessToken: String,
        refreshToken: String? = nil,
        tokenType: String = "Bearer",
        expiresIn: TimeInterval? = nil,
        scope: String? = nil,
        userId: String? = nil,
        createdAt: Date = Date()
    ) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.tokenType = tokenType
        self.expiresIn = expiresIn
        self.scope = scope
        self.userId = userId
        self.createdAt = createdAt
    }

    public var isExpired: Bool {
        guard let expiresIn = expiresIn else { return false }
        return Date().timeIntervalSince(createdAt) >= expiresIn
    }

    /// Default buffer time (in seconds) before expiry to consider token locally expired
    /// This prevents edge cases where token expires during a request
    public static let defaultExpiryBuffer: TimeInterval = 30

    /// Check if token is expired locally with a safety buffer
    /// - Parameter buffer: Time in seconds before actual expiry to consider expired (default: 30s)
    /// - Returns: true if token is expired or will expire within the buffer period
    ///
    /// Use this for local expiry checks to avoid making requests with tokens that are
    /// about to expire. This reduces unnecessary network calls and prevents race conditions.
    ///
    /// Example:
    /// ```swift
    /// if token.isLocallyExpired() {
    ///     // Token is expired or expires within 30 seconds, refresh it
    /// } else {
    ///     // Token is valid for at least 30 more seconds, safe to use
    /// }
    /// ```
    public func isLocallyExpired(buffer: TimeInterval = AuthToken.defaultExpiryBuffer) -> Bool {
        guard let expiresIn = expiresIn else { return false }
        let bufferedExpiresIn = expiresIn - buffer
        return Date().timeIntervalSince(createdAt) >= bufferedExpiresIn
    }

    /// Time remaining until token expires (in seconds)
    /// Returns nil if token has no expiration time set
    public var timeUntilExpiry: TimeInterval? {
        guard let expiresIn = expiresIn else { return nil }
        return expiresIn - Date().timeIntervalSince(createdAt)
    }

    /// Whether the token is known to be valid locally (not expired with buffer)
    /// Returns true if we can confidently use this token without server validation
    public var isLocallyValid: Bool {
        return !isLocallyExpired()
    }

    public var authorizationHeader: String {
        return "\(tokenType) \(accessToken)"
    }
}


// MARK: - Redacted descriptions

extension AuthToken: CustomStringConvertible, CustomDebugStringConvertible {
    /// A redacted representation; never includes the access or refresh token.
    public var description: String {
        "AuthToken(tokenType: \(tokenType), hasRefreshToken: \(refreshToken != nil), <redacted>)"
    }

    public var debugDescription: String { description }
}
