import Fluent
import Vapor
import AuthKitServer

final class RefreshToken: Model, Content {
    static let schema = "refresh_tokens"

    /// Token generator instance
    private static let tokenGenerator = TokenGenerator()

    @ID(key: .id)
    var id: UUID?

    @Field(key: "token")
    var token: String

    @Parent(key: "user_id")
    var user: User

    @Field(key: "expires_at")
    var expiresAt: Date

    @OptionalField(key: "revoked_at")
    var revokedAt: Date?

    @Timestamp(key: "created_at", on: .create)
    var createdAt: Date?

    @Timestamp(key: "updated_at", on: .update)
    var updatedAt: Date?

    init() { }

    init(
        id: UUID? = nil,
        token: String? = nil,
        userID: User.IDValue,
        expiresAt: Date? = nil
    ) {
        self.id = id
        self.token = token ?? Self.tokenGenerator.generateRefreshToken()
        self.$user.id = userID
        self.expiresAt = expiresAt ?? User.serverConfig.refreshTokenExpiresAt()
    }
}

// MARK: - Helper Methods

extension RefreshToken {
    var isValid: Bool {
        revokedAt == nil && expiresAt > Date()
    }
    
    func revoke() {
        revokedAt = Date()
    }
    
    static func generate(for user: User) throws -> RefreshToken {
        guard let userID = user.id else {
            throw Abort(.internalServerError, reason: "User must be saved before generating refresh token")
        }
        return RefreshToken(userID: userID)
    }
}