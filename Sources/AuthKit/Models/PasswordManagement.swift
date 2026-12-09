import Foundation

// MARK: - Password Management Request Models

public struct ForgotPasswordRequest: Codable {
    public let email: String

    public init(email: String) {
        self.email = email
    }
}

public struct ResetPasswordRequest: Codable {
    public let token: String
    public let newPassword: String

    private enum CodingKeys: String, CodingKey {
        case token
        case newPassword = "new_password"
    }

    public init(token: String, newPassword: String) {
        self.token = token
        self.newPassword = newPassword
    }
}

public struct ChangePasswordRequest: Codable {
    public let currentPassword: String
    public let newPassword: String

    private enum CodingKeys: String, CodingKey {
        case currentPassword = "current_password"
        case newPassword = "new_password"
    }

    public init(currentPassword: String, newPassword: String) {
        self.currentPassword = currentPassword
        self.newPassword = newPassword
    }
}

// MARK: - Password Management Response Models

public struct ForgotPasswordResponse: Codable, Equatable, Sendable {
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

public struct ResetPasswordResponse: Codable, Equatable, Sendable {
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

public struct ChangePasswordResponse: Codable, Equatable, Sendable {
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
