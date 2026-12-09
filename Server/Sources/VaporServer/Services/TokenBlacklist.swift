import Vapor
import Redis

/// Redis-based token blacklist for immediate JWT revocation
/// Tokens are blacklisted until their natural expiration
actor TokenBlacklist {
    private let app: Application
    private let keyPrefix: String

    init(app: Application, keyPrefix: String = "blacklist:token:") {
        self.app = app
        self.keyPrefix = keyPrefix
    }

    /// Blacklist a token until its expiration
    func blacklist(token: String, expiresAt: Date) async throws {
        let key = RedisKey("\(keyPrefix)\(token)")
        let ttl = Int(expiresAt.timeIntervalSinceNow)

        // Only blacklist if token hasn't expired yet
        guard ttl > 0 else { return }

        // Store token with TTL matching its expiration
        _ = try await app.redis.send(
            command: "SETEX",
            with: [
                RESPValue(from: key.rawValue),
                RESPValue(from: String(ttl)),
                RESPValue(from: "1")
            ]
        ).get()

        app.logger.info("[TokenBlacklist] Blacklisted token (expires in \(ttl)s)")
    }

    /// Check if a token is blacklisted
    func isBlacklisted(token: String) async throws -> Bool {
        let key = RedisKey("\(keyPrefix)\(token)")

        let result = try await app.redis.send(
            command: "EXISTS",
            with: [RESPValue(from: key.rawValue)]
        ).get()

        return (result.int ?? 0) > 0
    }

    /// Blacklist all tokens for a specific user until the given time
    func blacklistUserTokens(userId: UUID, expiresAt: Date) async throws {
        let key = RedisKey("blacklist:user:\(userId.uuidString)")
        let ttl = Int(expiresAt.timeIntervalSinceNow)

        guard ttl > 0 else { return }

        // Store user blacklist with timestamp
        _ = try await app.redis.send(
            command: "SETEX",
            with: [
                RESPValue(from: key.rawValue),
                RESPValue(from: String(ttl)),
                RESPValue(from: String(expiresAt.timeIntervalSince1970))
            ]
        ).get()

        app.logger.info("[TokenBlacklist] Blacklisted all tokens for user \(userId) (expires in \(ttl)s)")
    }

    /// Check if a user's tokens are blacklisted (for logout all devices)
    func isUserBlacklisted(userId: UUID, tokenIssuedAt: Date) async throws -> Bool {
        let key = RedisKey("blacklist:user:\(userId.uuidString)")

        let result = try await app.redis.send(
            command: "GET",
            with: [RESPValue(from: key.rawValue)]
        ).get()

        guard let timestampString = result.string,
              let blacklistTimestamp = Double(timestampString) else {
            return false
        }

        // Token is invalid if it was issued before the blacklist timestamp
        return tokenIssuedAt.timeIntervalSince1970 < blacklistTimestamp
    }
}

// MARK: - Application Extension

struct TokenBlacklistKey: StorageKey {
    typealias Value = TokenBlacklist
}

extension Application {
    var tokenBlacklist: TokenBlacklist? {
        get { storage[TokenBlacklistKey.self] }
        set { storage[TokenBlacklistKey.self] = newValue }
    }

    func configureTokenBlacklist() {
        // Only configure if Redis is available
        guard redisRateLimiter != nil else {
            logger.info("[VaporServer] Token blacklist disabled (requires Redis)")
            return
        }

        let blacklist = TokenBlacklist(app: self)
        self.tokenBlacklist = blacklist

        logger.info("[VaporServer] Token blacklist configured (immediate revocation enabled)")
    }
}

extension Request {
    var tokenBlacklist: TokenBlacklist? {
        application.tokenBlacklist
    }
}
