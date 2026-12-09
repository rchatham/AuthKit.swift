import Foundation

/// Standard OAuth 2.0 token response
public struct TokenResponse: Codable, Sendable, Equatable {
    public let accessToken: String
    public let tokenType: String
    public let expiresIn: Int
    public let refreshToken: String?

    public init(
        accessToken: String,
        tokenType: String = "Bearer",
        expiresIn: Int = 900,
        refreshToken: String? = nil
    ) {
        self.accessToken = accessToken
        self.tokenType = tokenType
        self.expiresIn = expiresIn
        self.refreshToken = refreshToken
    }

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
        case refreshToken = "refresh_token"
    }
}

/// Login response with user ID
public struct LoginResponse<UserID: Codable & Sendable>: Codable, Sendable {
    public let token: String
    public let userId: UserID
    public let refreshToken: String?

    public init(token: String, userId: UserID, refreshToken: String? = nil) {
        self.token = token
        self.userId = userId
        self.refreshToken = refreshToken
    }

    enum CodingKeys: String, CodingKey {
        case token
        case userId = "user_id"
        case refreshToken = "refresh_token"
    }
}

/// Simple message response
public struct MessageResponse: Codable, Sendable, Equatable {
    public let message: String

    public init(message: String) {
        self.message = message
    }
}

/// Error response with optional details
public struct ErrorResponse: Codable, Sendable, Equatable {
    public let error: Bool
    public let reason: String

    public init(reason: String) {
        self.error = true
        self.reason = reason
    }
}

/// Token validation response
public struct ValidationResponse<UserID: Codable & Sendable>: Codable, Sendable {
    public let valid: Bool
    public let userId: UserID?

    public init(valid: Bool, userId: UserID? = nil) {
        self.valid = valid
        self.userId = userId
    }

    enum CodingKeys: String, CodingKey {
        case valid
        case userId = "user_id"
    }
}

/// Decoded JWT token payload
public struct TokenPayload: Sendable, Equatable {
    public let userId: String
    public let email: String?
    public let isAdmin: Bool
    public let issuedAt: Date
    public let expiresAt: Date

    public init(
        userId: String,
        email: String? = nil,
        isAdmin: Bool = false,
        issuedAt: Date,
        expiresAt: Date
    ) {
        self.userId = userId
        self.email = email
        self.isAdmin = isAdmin
        self.issuedAt = issuedAt
        self.expiresAt = expiresAt
    }

    /// Check if the token has expired
    public var isExpired: Bool {
        expiresAt < Date()
    }
}
