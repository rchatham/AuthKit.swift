import Vapor
import JWT
import JWTKit
import AuthKitServer

// MARK: - JWT Payload

struct JWTPayload: JWTKit.JWTPayload {
    enum CodingKeys: String, CodingKey {
        case subject = "sub"
        case expiration = "exp"
        case issuedAt = "iat"
        case userID = "uid"
        case email = "email"
        case isAdmin = "admin"
    }
    
    // Standard JWT claims
    var subject: SubjectClaim
    var expiration: ExpirationClaim
    var issuedAt: IssuedAtClaim
    
    // Custom claims
    var userID: UUID
    var email: String
    var isAdmin: Bool
    
    func verify(using algorithm: some JWTAlgorithm) async throws {
        try expiration.verifyNotExpired()
    }
}

// MARK: - JWT Service

struct JWTService {
    let app: Application
    
    init(_ app: Application) {
        self.app = app
    }
    
    func generateAccessToken(for user: User) async throws -> String {
        guard let userID = user.id else {
            throw Abort(.internalServerError, reason: "User must have an ID")
        }
        
        let payload = JWTPayload(
            subject: SubjectClaim(value: userID.uuidString),
            expiration: ExpirationClaim(value: Date().addingTimeInterval(User.serverConfig.accessTokenLifetime)),
            issuedAt: IssuedAtClaim(value: Date()),
            userID: userID,
            email: user.email,
            isAdmin: user.isAdmin
        )
        
        return try await app.jwt.keys.sign(payload, header: .init())
    }
    
    func verify(_ token: String) async throws -> JWTPayload {
        try await app.jwt.keys.verify(token, as: JWTPayload.self)
    }
}

// MARK: - JWT Configuration

extension Application {
    var jwtService: JWTService {
        JWTService(self)
    }
    
    /// The shortest key HMAC-SHA256 signing accepts, in bytes.
    static let minimumSigningKeyBytes = 32

    /// Configures HMAC signing from the JWT secret, enforcing ``JWTSecretPolicy``.
    ///
    /// Outside development a missing, blank, placeholder or short secret stops
    /// startup. Development falls back to the policy's default with a warning,
    /// and accepts a placeholder, but still needs 32 bytes to sign with.
    /// - Parameter rawSecret: The configured secret. Defaults to the `JWT_SECRET`
    ///   environment variable; tests pass a value directly.
    func configureJWT(rawSecret: String? = Environment.get("JWT_SECRET")) async throws {
        let resolution: JWTSecretResolution
        do {
            resolution = try JWTSecretPolicy.standard.resolve(
                rawValue: rawSecret,
                environmentName: environment.name,
                isDevelopment: environment == .development
            )
        } catch let error as JWTSecretError {
            // The error never carries the secret, so it is safe to log and return.
            let reason = error.errorDescription ?? "JWT_SECRET is not acceptable"
            logger.critical("[VaporServer] CRITICAL: \(reason)")
            throw Abort(.internalServerError, reason: reason)
        }

        // The policy tolerates a short secret in development, but HMAC-SHA256
        // needs a key at least as long as its 32-byte output and JWTKit refuses
        // anything shorter, so this server cannot start with one in any environment.
        guard resolution.secret.utf8.count >= Self.minimumSigningKeyBytes else {
            let reason = "JWT_SECRET must be at least \(Self.minimumSigningKeyBytes) bytes to sign tokens with HMAC-SHA256"
            logger.critical("[VaporServer] CRITICAL: \(reason)")
            throw Abort(.internalServerError, reason: reason)
        }

        if let warning = resolution.warning {
            logger.warning("[VaporServer] ⚠️  \(warning)")
        } else if resolution.secret.count < 64 {
            logger.warning("[VaporServer] ⚠️  JWT_SECRET may be weak - use at least 64 random characters")
            logger.warning("[VaporServer]    Generate with: openssl rand -base64 64")
        }

        let key = HMACKey(from: Data(resolution.secret.utf8))
        await jwt.keys.add(hmac: key, digestAlgorithm: .sha256)
        logger.info("[VaporServer] JWT configured successfully")
    }
}

// MARK: - JWT Authenticator

struct JWTBearerAuthenticator: AsyncBearerAuthenticator {
    // No need for typealias, User is already in scope

    func authenticate(bearer: BearerAuthorization, for request: Request) async throws {
        do {
            let payload = try await request.application.jwtService.verify(bearer.token)

            // Check token blacklist (if enabled)
            if let blacklist = request.tokenBlacklist {
                // Check if specific token is blacklisted
                if try await blacklist.isBlacklisted(token: bearer.token) {
                    request.logger.info("[Auth] Token is blacklisted")
                    return
                }

                // Check if all user tokens are blacklisted (logout all devices)
                if try await blacklist.isUserBlacklisted(userId: payload.userID, tokenIssuedAt: payload.issuedAt.value) {
                    request.logger.info("[Auth] User tokens blacklisted (logout all devices)")
                    return
                }
            }

            // Find user by ID from JWT
            guard let user = try await User.find(payload.userID, on: request.db) else {
                return // User not found, but don't throw - just don't authenticate
            }

            // Verify user is not locked
            if user.isLocked() {
                return
            }

            // Authenticate the request
            request.auth.login(user)
        } catch {
            // Invalid token, but don't throw - just don't authenticate
            return
        }
    }
}