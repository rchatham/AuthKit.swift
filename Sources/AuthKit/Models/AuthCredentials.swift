import Foundation

public struct AuthCredentials: Codable, Sendable {
    public let username: String
    public let password: String

    public init(username: String, password: String) {
        self.username = username
        self.password = password
    }
}

public struct AuthRegistration: Codable, Sendable {
    public let username: String
    public let email: String
    public let password: String
    public let firstName: String?
    public let lastName: String?

    public init(
        username: String,
        email: String,
        password: String,
        firstName: String? = nil,
        lastName: String? = nil
    ) {
        self.username = username
        self.email = email
        self.password = password
        self.firstName = firstName
        self.lastName = lastName
    }
}


// MARK: - Redacted descriptions

extension AuthCredentials: CustomStringConvertible, CustomDebugStringConvertible {
    /// A redacted representation; never includes the username or password.
    public var description: String { "AuthCredentials(<redacted>)" }

    public var debugDescription: String { description }
}

extension AuthRegistration: CustomStringConvertible, CustomDebugStringConvertible {
    /// A redacted representation; never includes the username, email or password.
    public var description: String { "AuthRegistration(<redacted>)" }

    public var debugDescription: String { description }
}
