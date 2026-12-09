import Vapor
import Redis

struct RateLimitMiddleware: AsyncMiddleware {
    let maxAttempts: Int
    let windowSeconds: Int
    let endpoint: String

    init(
        maxAttempts: Int = 5,
        windowSeconds: Int = 60,
        endpoint: String
    ) {
        self.maxAttempts = maxAttempts
        self.windowSeconds = windowSeconds
        self.endpoint = endpoint
    }

    func respond(to request: Request, chainingTo next: AsyncResponder) async throws -> Response {
        // Get client identifier (IP address or authenticated user ID)
        let identifier = getIdentifier(from: request)

        // Try Redis rate limiting first, fall back to database
        if let redisRateLimiter = request.redisRateLimiter {
            return try await checkRedisRateLimit(
                request: request,
                next: next,
                rateLimiter: redisRateLimiter,
                identifier: identifier
            )
        } else {
            return try await checkDatabaseRateLimit(
                request: request,
                next: next,
                identifier: identifier
            )
        }
    }

    // MARK: - Redis Rate Limiting

    private func checkRedisRateLimit(
        request: Request,
        next: AsyncResponder,
        rateLimiter: RedisRateLimiter,
        identifier: String
    ) async throws -> Response {
        do {
            let result = try await rateLimiter.check(
                identifier: identifier,
                endpoint: endpoint,
                maxAttempts: maxAttempts,
                windowSeconds: windowSeconds
            )

            if !result.allowed {
                throw Abort(
                    .tooManyRequests,
                    headers: result.headers,
                    reason: "Rate limit exceeded. Please try again later."
                )
            }

            // Execute the request
            var response = try await next.respond(to: request)

            // Add rate limit headers to response
            for (name, value) in result.headers {
                response.headers.add(name: name, value: value)
            }

            return response
        } catch let error as Abort {
            // Re-throw Abort errors (rate limit exceeded)
            throw error
        } catch {
            // Redis failure - log error and fall back to database rate limiting
            request.logger.error("[VaporServer] Redis rate limiting failed: \(error)")
            request.logger.warning("[VaporServer] Falling back to database rate limiting")

            return try await checkDatabaseRateLimit(
                request: request,
                next: next,
                identifier: identifier
            )
        }
    }

    // MARK: - Database Rate Limiting (Fallback)

    private func checkDatabaseRateLimit(
        request: Request,
        next: AsyncResponder,
        identifier: String
    ) async throws -> Response {
        let allowed = try await RateLimit.check(
            request.db,
            identifier: identifier,
            endpoint: endpoint,
            maxAttempts: maxAttempts,
            windowSeconds: TimeInterval(windowSeconds)
        )

        if !allowed {
            var headers = HTTPHeaders()
            headers.add(name: "Retry-After", value: String(windowSeconds))
            headers.add(name: "X-RateLimit-Limit", value: String(maxAttempts))
            headers.add(name: "X-RateLimit-Remaining", value: "0")
            throw Abort(
                .tooManyRequests,
                headers: headers,
                reason: "Rate limit exceeded. Please try again later."
            )
        }

        return try await next.respond(to: request)
    }

    private func getIdentifier(from request: Request) -> String {
        // If user is authenticated, use their ID
        if let user = request.auth.get(User.self),
           let userID = user.id {
            return "user:\(userID.uuidString)"
        }

        // Otherwise use IP address
        return "ip:\(request.remoteAddress?.hostname ?? "unknown")"
    }
}

// MARK: - Rate Limit Configuration

extension Application {
    func configureRateLimiting() {
        // Schedule cleanup of old rate limit entries every hour
        _ = self.eventLoopGroup.next().scheduleRepeatedTask(
            initialDelay: .seconds(60),
            delay: .hours(1)
        ) { _ in
            Task {
                do {
                    let oneHourAgo = Date().addingTimeInterval(-3600)
                    try await RateLimit.cleanup(self.db, olderThan: oneHourAgo)
                    self.logger.info("Cleaned up old rate limit entries")
                } catch {
                    self.logger.error("Failed to cleanup rate limits: \(error)")
                }
            }
        }
    }
}