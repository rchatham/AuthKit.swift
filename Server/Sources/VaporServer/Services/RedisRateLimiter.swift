import Vapor
import Redis

/// Redis-based rate limiter using the sliding window algorithm
/// Provides high-performance rate limiting with automatic expiration
actor RedisRateLimiter {
    private let app: Application
    private let keyPrefix: String

    init(app: Application, keyPrefix: String = "rate_limit:") {
        self.app = app
        self.keyPrefix = keyPrefix
    }

    /// Check if a request is allowed under the rate limit
    /// - Parameters:
    ///   - identifier: Unique identifier for the client (e.g., IP address, user ID)
    ///   - endpoint: The endpoint being rate limited
    ///   - maxAttempts: Maximum number of attempts allowed in the window
    ///   - windowSeconds: Time window in seconds
    /// - Returns: A tuple of (allowed, remaining, resetTime)
    func check(
        identifier: String,
        endpoint: String,
        maxAttempts: Int,
        windowSeconds: Int
    ) async throws -> RateLimitResult {
        let key = RedisKey("\(keyPrefix)\(endpoint):\(identifier)")
        let now = Date()
        let windowStart = now.addingTimeInterval(-Double(windowSeconds))

        let currentTimestamp = now.timeIntervalSince1970
        let windowStartTimestamp = windowStart.timeIntervalSince1970

        // Remove old entries outside the window using raw command
        _ = try await app.redis.send(
            command: "ZREMRANGEBYSCORE",
            with: [
                RESPValue(from: key.rawValue),
                RESPValue(from: "-inf"),
                RESPValue(from: String(windowStartTimestamp))
            ]
        ).get()

        // Add current request
        _ = try await app.redis.send(
            command: "ZADD",
            with: [
                RESPValue(from: key.rawValue),
                RESPValue(from: String(currentTimestamp)),
                RESPValue(from: UUID().uuidString)
            ]
        ).get()

        // Count current requests in window
        let countResp = try await app.redis.send(
            command: "ZCOUNT",
            with: [
                RESPValue(from: key.rawValue),
                RESPValue(from: String(windowStartTimestamp)),
                RESPValue(from: "+inf")
            ]
        ).get()

        let count = countResp.int ?? 0

        // Set expiration to clean up old keys
        _ = try await app.redis.send(
            command: "EXPIRE",
            with: [
                RESPValue(from: key.rawValue),
                RESPValue(from: String(windowSeconds))
            ]
        ).get()

        let remaining = max(0, maxAttempts - count)
        let resetTime = now.addingTimeInterval(Double(windowSeconds))
        let allowed = count <= maxAttempts

        return RateLimitResult(
            allowed: allowed,
            remaining: remaining,
            resetTime: resetTime,
            limit: maxAttempts
        )
    }

    /// Reset rate limit for a specific identifier and endpoint
    func reset(identifier: String, endpoint: String) async throws {
        let key = RedisKey("\(keyPrefix)\(endpoint):\(identifier)")
        _ = try await app.redis.send(
            command: "DEL",
            with: [RESPValue(from: key.rawValue)]
        ).get()
    }

    /// Check if Redis is healthy and responding
    func isHealthy() async -> Bool {
        do {
            // Simple PING command to verify connectivity
            let response = try await app.redis.send(command: "PING").get()
            return response.string?.uppercased() == "PONG"
        } catch {
            return false
        }
    }

    /// Get current rate limit status without incrementing
    func status(
        identifier: String,
        endpoint: String,
        maxAttempts: Int,
        windowSeconds: Int
    ) async throws -> RateLimitResult {
        let key = RedisKey("\(keyPrefix)\(endpoint):\(identifier)")
        let now = Date()
        let windowStart = now.addingTimeInterval(-Double(windowSeconds))

        // Count current requests in window without adding new one
        let countResp = try await app.redis.send(
            command: "ZCOUNT",
            with: [
                RESPValue(from: key.rawValue),
                RESPValue(from: String(windowStart.timeIntervalSince1970)),
                RESPValue(from: "+inf")
            ]
        ).get()

        let count = countResp.int ?? 0

        let remaining = max(0, maxAttempts - count)
        let resetTime = now.addingTimeInterval(Double(windowSeconds))
        let allowed = count < maxAttempts

        return RateLimitResult(
            allowed: allowed,
            remaining: remaining,
            resetTime: resetTime,
            limit: maxAttempts
        )
    }
}

/// Result of a rate limit check
struct RateLimitResult {
    let allowed: Bool
    let remaining: Int
    let resetTime: Date
    let limit: Int

    var headers: HTTPHeaders {
        var headers = HTTPHeaders()
        headers.add(name: "X-RateLimit-Limit", value: String(limit))
        headers.add(name: "X-RateLimit-Remaining", value: String(remaining))
        headers.add(name: "X-RateLimit-Reset", value: String(Int(resetTime.timeIntervalSince1970)))
        if !allowed {
            headers.add(name: "Retry-After", value: String(Int(resetTime.timeIntervalSinceNow)))
        }
        return headers
    }
}

// MARK: - Application Extension

struct RedisRateLimiterKey: StorageKey {
    typealias Value = RedisRateLimiter
}

extension Application {
    var redisRateLimiter: RedisRateLimiter? {
        get { storage[RedisRateLimiterKey.self] }
        set { storage[RedisRateLimiterKey.self] = newValue }
    }

    /// Configure Redis for rate limiting
    /// Falls back to database-based rate limiting if Redis is not configured
    func configureRedisRateLimiting() throws {
        guard let redisURL = Environment.get("REDIS_URL") else {
            logger.warning("[VaporServer] REDIS_URL not set - using database-based rate limiting")
            logger.warning("[VaporServer]    For production, set REDIS_URL for better performance")
            return
        }

        // Configure Redis
        try redis.configuration = .init(url: redisURL)

        // Create rate limiter
        let rateLimiter = RedisRateLimiter(app: self)
        self.redisRateLimiter = rateLimiter

        logger.info("[VaporServer] Redis rate limiting configured")
    }

    /// Check if Redis rate limiting is available
    var isRedisRateLimitingEnabled: Bool {
        redisRateLimiter != nil
    }
}

// MARK: - Request Extension

extension Request {
    var redisRateLimiter: RedisRateLimiter? {
        application.redisRateLimiter
    }
}
