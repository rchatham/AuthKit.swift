import Fluent
import Vapor
import AuthKitServer

final class User: Model, Content, Authenticatable {
    static let schema = "users"
    
    @ID(key: .id)
    var id: UUID?
    
    @Field(key: "email")
    var email: String
    
    @Field(key: "name")
    var name: String
    
    @Field(key: "password_hash")
    var passwordHash: String
    
    @Field(key: "is_admin")
    var isAdmin: Bool
    
    @Field(key: "is_email_verified")
    var isEmailVerified: Bool
    
    @OptionalField(key: "email_verification_token")
    var emailVerificationToken: String?
    
    @OptionalField(key: "email_verification_expires_at")
    var emailVerificationExpiresAt: Date?
    
    @OptionalField(key: "password_reset_token")
    var passwordResetToken: String?
    
    @OptionalField(key: "password_reset_expires_at")
    var passwordResetExpiresAt: Date?
    
    @Field(key: "failed_login_attempts")
    var failedLoginAttempts: Int
    
    @OptionalField(key: "locked_until")
    var lockedUntil: Date?
    
    @Timestamp(key: "created_at", on: .create)
    var createdAt: Date?
    
    @Timestamp(key: "updated_at", on: .update)
    var updatedAt: Date?
    
    init() { }
    
    init(
        id: UUID? = nil,
        email: String,
        name: String,
        passwordHash: String,
        isAdmin: Bool = false,
        isEmailVerified: Bool = false
    ) {
        self.id = id
        self.email = email
        self.name = name
        self.passwordHash = passwordHash
        self.isAdmin = isAdmin
        self.isEmailVerified = isEmailVerified
        self.failedLoginAttempts = 0
    }
}

// MARK: - Public Response Models

extension User {
    struct Public: Content {
        let id: UUID?
        let email: String
        let name: String
        let isAdmin: Bool
        let isEmailVerified: Bool
        let createdAt: Date?
    }
    
    func asPublic() -> Public {
        Public(
            id: id,
            email: email,
            name: name,
            isAdmin: isAdmin,
            isEmailVerified: isEmailVerified,
            createdAt: createdAt
        )
    }
}

// MARK: - AuthUser Conformance

extension User: AuthUser {
    typealias UserID = UUID

    var authUserId: UUID? { id }
}

// MARK: - Helper Methods

extension User {
    /// Server configuration (can be customized per-application)
    static var serverConfig: AuthServerConfig = .default

    /// Token generator instance
    private static let tokenGenerator = TokenGenerator()

    func isLocked() -> Bool {
        Self.serverConfig.lockout.isLocked(lockedUntil: lockedUntil)
    }

    func incrementFailedAttempts() {
        failedLoginAttempts += 1
        if Self.serverConfig.lockout.shouldLock(failedAttempts: failedLoginAttempts) {
            lockedUntil = Self.serverConfig.lockout.lockoutExpiresAt()
        }
    }

    func resetFailedAttempts() {
        failedLoginAttempts = 0
        lockedUntil = nil
    }

    func generateEmailVerificationToken() {
        emailVerificationToken = Self.tokenGenerator.generateVerificationToken()
        emailVerificationExpiresAt = Self.serverConfig.emailVerificationExpiresAt()
    }

    func generatePasswordResetToken() {
        passwordResetToken = Self.tokenGenerator.generatePasswordResetToken()
        passwordResetExpiresAt = Self.serverConfig.passwordResetExpiresAt()
    }

    func verifyEmail() {
        isEmailVerified = true
        emailVerificationToken = nil
        emailVerificationExpiresAt = nil
    }

    func clearPasswordResetToken() {
        passwordResetToken = nil
        passwordResetExpiresAt = nil
    }
}