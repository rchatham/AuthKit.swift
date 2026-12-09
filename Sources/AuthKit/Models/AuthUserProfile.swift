import Foundation

/// A user identifier in whichever shape the server uses.
public enum AuthUserID: Hashable, Sendable, CustomStringConvertible {
    /// A UUID, as AuthKit's own Vapor server issues.
    case uuid(UUID)
    /// Any other non-empty text identifier.
    case string(String)
    /// A numeric identifier.
    case integer(Int)

    /// Creates an identifier from text, as a UUID when the text is one.
    public init(_ text: String) {
        if let uuid = UUID(uuidString: text) {
            self = .uuid(uuid)
        } else {
            self = .string(text)
        }
    }

    /// The identifier as a UUID, or nil when it is not one.
    public var uuidValue: UUID? {
        if case .uuid(let value) = self { return value }
        return nil
    }

    /// The identifier as text: a UUID in its standard form, or an integer in decimal.
    public var stringValue: String {
        switch self {
        case .uuid(let value): return value.uuidString
        case .string(let value): return value
        case .integer(let value): return String(value)
        }
    }

    public var description: String { stringValue }
}

extension AuthUserID: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let integer = try? container.decode(Int.self) {
            self = .integer(integer)
            return
        }
        let text = try container.decode(String.self)
        guard !text.isEmpty else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Empty user identifier")
        }
        self.init(text)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .integer(let value): try container.encode(value)
        case .uuid, .string: try container.encode(stringValue)
        }
    }
}

/// A user's profile, decoded tolerantly from the shapes auth servers return.
///
/// Decoding accepts camel case or snake case keys, an `id` that is a UUID, a
/// string or an integer (also under `user_id` or `userId`), a `name`, a
/// `username` or both, and a `createdAt` that is an ISO 8601 string with or
/// without fractional seconds, or a Unix timestamp. Missing `isAdmin` and
/// `isEmailVerified` flags decode as `false`.
///
/// Unlike ``UserProfile``, this type can decode the profile of AuthKit's own
/// Vapor server.
public struct AuthUserProfile: Equatable, Sendable {
    /// The user's identifier, when the server sends one.
    public let id: AuthUserID?
    /// The user's email address.
    public let email: String
    /// The user's display name, when the server sends one.
    public let name: String?
    /// The user's login name, when the server sends one.
    public let username: String?
    /// Whether the user is an administrator.
    public let isAdmin: Bool
    /// Whether the user's email address has been verified.
    public let isEmailVerified: Bool
    /// When the account was created, when the server sends it.
    public let createdAt: Date?

    /// The name to show for the user: the display name, or the login name when there is none.
    public var displayName: String? { name ?? username }

    public init(
        id: AuthUserID? = nil,
        email: String,
        name: String? = nil,
        username: String? = nil,
        isAdmin: Bool = false,
        isEmailVerified: Bool = false,
        createdAt: Date? = nil
    ) {
        self.id = id
        self.email = email
        self.name = name
        self.username = username
        self.isAdmin = isAdmin
        self.isEmailVerified = isEmailVerified
        self.createdAt = createdAt
    }

    /// Bridges a legacy ``UserProfile`` into the flexible shape.
    public init(_ profile: UserProfile) {
        self.init(
            id: .integer(profile.id),
            email: profile.email,
            username: profile.username,
            isAdmin: profile.isAdmin,
            createdAt: profile.createdAt.flatMap(Self.parseISO8601)
        )
    }
}

extension AuthUserProfile: Codable {
    private enum CodingKeys: String, CodingKey, CaseIterable {
        case id
        case userIdSnake = "user_id"
        case userIdCamel = "userId"
        case email, name, username
        case isAdmin
        case isAdminSnake = "is_admin"
        case isEmailVerified
        case isEmailVerifiedSnake = "is_email_verified"
        case emailVerified
        case emailVerifiedSnake = "email_verified"
        case createdAt
        case createdAtSnake = "created_at"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        var identifier: AuthUserID?
        for key in [CodingKeys.id, .userIdSnake, .userIdCamel] where identifier == nil {
            identifier = try? container.decode(AuthUserID.self, forKey: key)
        }
        id = identifier

        email = try container.decode(String.self, forKey: .email)
        name = try container.decodeIfPresent(String.self, forKey: .name)
        username = try container.decodeIfPresent(String.self, forKey: .username)
        isAdmin = try Self.firstBool(in: container, keys: [.isAdmin, .isAdminSnake]) ?? false
        isEmailVerified = try Self.firstBool(
            in: container,
            keys: [.isEmailVerified, .isEmailVerifiedSnake, .emailVerified, .emailVerifiedSnake]
        ) ?? false

        var created: Date?
        for key in [CodingKeys.createdAt, .createdAtSnake] where created == nil && container.contains(key) {
            if try container.decodeNil(forKey: key) { continue }
            if let seconds = try? container.decode(Double.self, forKey: key) {
                created = Date(timeIntervalSince1970: seconds)
            } else {
                let text = try container.decode(String.self, forKey: key)
                guard let date = Self.parseISO8601(text) else {
                    throw DecodingError.dataCorruptedError(
                        forKey: key, in: container, debugDescription: "Invalid ISO 8601 profile date")
                }
                created = date
            }
        }
        createdAt = created
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(id, forKey: .id)
        try container.encode(email, forKey: .email)
        try container.encodeIfPresent(name, forKey: .name)
        try container.encodeIfPresent(username, forKey: .username)
        try container.encode(isAdmin, forKey: .isAdmin)
        try container.encode(isEmailVerified, forKey: .isEmailVerified)
        if let createdAt {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            try container.encode(formatter.string(from: createdAt), forKey: .createdAt)
        }
    }

    private static func firstBool(
        in container: KeyedDecodingContainer<CodingKeys>,
        keys: [CodingKeys]
    ) throws -> Bool? {
        for key in keys {
            if let value = try container.decodeIfPresent(Bool.self, forKey: key) {
                return value
            }
        }
        return nil
    }

    /// Parses an ISO 8601 date with or without fractional seconds.
    ///
    /// A formatter is created per call because `ISO8601DateFormatter` is not `Sendable`.
    static func parseISO8601(_ text: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }
}
