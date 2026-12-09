import Foundation

// MARK: - Email Verification Request Models

public struct VerifyEmailRequest: Codable {
    public let token: String

    public init(token: String) {
        self.token = token
    }
}

public struct ResendVerificationRequest: Codable {
    public let email: String

    public init(email: String) {
        self.email = email
    }
}

// MARK: - Email Verification Response Models

public struct VerifyEmailResponse: Codable, Equatable, Sendable {
    /// Whether the server reported success. A 2xx response that omits the field counts as success.
    public let success: Bool
    public let message: String?
    public let token: String?  // Optional auto-login token
    /// The user's identifier when the server sends an integer one.
    public let userId: Int?
    /// The user's identifier as text, whether the server sent a string, a UUID or an integer.
    public let userIdentifier: String?

    private enum CodingKeys: String, CodingKey {
        case success, message, token
        case userId = "user_id"
        case userIdCamel = "userId"
    }

    public init(
        success: Bool,
        message: String? = nil,
        token: String? = nil,
        userId: Int? = nil,
        userIdentifier: String? = nil
    ) {
        self.success = success
        self.message = message
        self.token = token
        self.userId = userId
        self.userIdentifier = userIdentifier ?? userId.map(String.init)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        success = try container.decodeIfPresent(Bool.self, forKey: .success) ?? true
        message = try container.decodeIfPresent(String.self, forKey: .message)
        token = try container.decodeIfPresent(String.self, forKey: .token)

        var integer: Int?
        var text: String?
        for key in [CodingKeys.userId, .userIdCamel] where integer == nil && text == nil {
            if let value = try? container.decode(Int.self, forKey: key) {
                integer = value
            } else if let value = try? container.decode(String.self, forKey: key), !value.isEmpty {
                text = value
            }
        }
        userId = integer
        userIdentifier = text ?? integer.map(String.init)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(success, forKey: .success)
        try container.encodeIfPresent(message, forKey: .message)
        try container.encodeIfPresent(token, forKey: .token)
        if let userId {
            try container.encode(userId, forKey: .userId)
        } else {
            try container.encodeIfPresent(userIdentifier, forKey: .userId)
        }
    }
}

public struct ResendVerificationResponse: Codable, Equatable, Sendable {
    /// Whether the server reported success. A 2xx response that omits the field counts as success.
    public let success: Bool
    public let message: String?

    public init(success: Bool, message: String? = nil) {
        self.success = success
        self.message = message
    }

    public init(from decoder: Decoder) throws {
        (success, message) = try decodeLenientStatus(from: decoder)
    }
}

/// Decodes the `{success, message}` body shared by the status responses.
///
/// Servers such as AuthKit's own answer with `{"message": "..."}` alone, so a
/// missing `success` on a response that was already 2xx counts as success.
func decodeLenientStatus(from decoder: Decoder) throws -> (success: Bool, message: String?) {
    let container = try decoder.container(keyedBy: LenientStatusKeys.self)
    return (
        try container.decodeIfPresent(Bool.self, forKey: .success) ?? true,
        try container.decodeIfPresent(String.self, forKey: .message)
    )
}

private enum LenientStatusKeys: String, CodingKey {
    case success, message
}

// MARK: - Email Verification Status

public enum EmailVerificationStatus: String, Codable {
    case verified
    case pending
    case expired
    case invalid
}
