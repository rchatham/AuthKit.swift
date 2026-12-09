import Vapor
import Fluent
import Redis

// MARK: - Enhanced Health Check Routes

/// Registers health check endpoints with comprehensive service diagnostics.
///
/// Endpoints:
/// - `GET /health` - Basic health check (fast, for load balancers)
/// - `GET /health/ready` - Readiness check (all services healthy)
/// - `GET /health/live` - Liveness check (process is running)
/// - `GET /health/detailed` - Detailed diagnostics (admin only in production)
func registerHealthRoutes(_ app: Application) throws {
    // Basic health check - fast response for load balancers/orchestrators
    app.get("health") { req async throws -> EnhancedHealthResponse in
        // Quick checks without detailed timing
        let dbHealthy = await checkDatabaseHealth(req)
        let redisHealthy = await checkRedisHealth(req.application)

        let status: HealthStatus = (dbHealthy && redisHealthy) ? .healthy : .degraded

        return EnhancedHealthResponse(
            status: status.rawValue,
            timestamp: ISO8601DateFormatter().string(from: Date()),
            version: AppVersion.current,
            uptime: getUptime(app: req.application),
            services: .init(
                database: .init(status: dbHealthy ? .up : .down),
                email: .init(status: req.application.isEmailServiceConfigured ? .up : .notConfigured),
                redis: .init(status: redisHealthy ? .up : (req.application.isRedisRateLimitingEnabled ? .down : .notConfigured))
            )
        )
    }

    // Kubernetes readiness probe - returns 503 if not ready to receive traffic
    app.get("health", "ready") { req async throws -> Response in
        let dbHealthy = await checkDatabaseHealth(req)
        let redisHealthy = await checkRedisHealth(req.application)

        // For readiness, database must be healthy
        // Redis can be down if we have database fallback
        let ready = dbHealthy

        let response = ReadinessResponse(
            ready: ready,
            checks: .init(
                database: dbHealthy,
                redis: redisHealthy,
                migrations: true // Assumed if we got this far
            )
        )

        return Response(
            status: ready ? .ok : .serviceUnavailable,
            body: .init(data: try JSONEncoder().encode(response))
        )
    }

    // Kubernetes liveness probe - returns 503 only if process should be killed
    app.get("health", "live") { req async -> LivenessResponse in
        return LivenessResponse(
            alive: true,
            pid: getpid(),
            timestamp: ISO8601DateFormatter().string(from: Date())
        )
    }

    // Detailed health check - includes latency metrics
    // In production, this should be protected or rate-limited
    let detailedRoutes: RoutesBuilder
    if app.environment == .production {
        // Require admin auth in production
        detailedRoutes = app.grouped(JWTBearerAuthenticator())
            .grouped(User.guardMiddleware())
            .grouped(AdminMiddleware())
    } else {
        detailedRoutes = app
    }

    detailedRoutes.get("health", "detailed") { req async throws -> DetailedHealthResponse in
        let startTime = Date()

        // Database health with latency
        let dbStart = Date()
        let dbHealthy = await checkDatabaseHealth(req)
        let dbLatency = Date().timeIntervalSince(dbStart) * 1000

        // Redis health with latency
        let redisStart = Date()
        let redisHealthy = await checkRedisHealth(req.application)
        let redisLatency = Date().timeIntervalSince(redisStart) * 1000

        // Get connection pool stats if available
        let dbConnections = await getDatabaseConnectionStats(req.application)

        // Calculate overall status
        let status: HealthStatus
        if !dbHealthy {
            status = .unhealthy
        } else if !redisHealthy && req.application.isRedisRateLimitingEnabled {
            status = .degraded
        } else {
            status = .healthy
        }

        let totalLatency = Date().timeIntervalSince(startTime) * 1000

        return DetailedHealthResponse(
            status: status.rawValue,
            timestamp: ISO8601DateFormatter().string(from: Date()),
            version: AppVersion.current,
            environment: req.application.environment.name,
            uptime: getUptime(app: req.application),
            uptimeFormatted: formatUptime(app: req.application),
            responseTimeMs: totalLatency,
            services: .init(
                database: .init(
                    status: dbHealthy ? .up : .down,
                    latencyMs: dbLatency,
                    connections: dbConnections
                ),
                email: .init(
                    status: req.application.isEmailServiceConfigured ? .up : .notConfigured,
                    provider: req.application.isEmailServiceConfigured ? "smtp" : "mock"
                ),
                redis: .init(
                    status: redisHealthy ? .up : (req.application.isRedisRateLimitingEnabled ? .down : .notConfigured),
                    latencyMs: req.application.isRedisRateLimitingEnabled ? redisLatency : nil
                )
            ),
            features: .init(
                emailVerification: req.application.isEmailServiceConfigured,
                rateLimiting: true,
                redisRateLimiting: req.application.isRedisRateLimitingEnabled,
                tokenBlacklist: req.application.isRedisRateLimitingEnabled,
                httpsRedirect: Environment.get("SKIP_HTTPS_REDIRECT") != "true"
            )
        )
    }
}

// MARK: - Health Check Helpers

private func checkDatabaseHealth(_ req: Request) async -> Bool {
    do {
        // Execute a simple query to verify database connectivity
        _ = try await User.query(on: req.db).count()
        return true
    } catch {
        req.logger.error("[Health] Database check failed: \(error)")
        return false
    }
}

private func checkRedisHealth(_ app: Application) async -> Bool {
    guard let rateLimiter = app.storage[RedisRateLimiterKey.self] else {
        return false
    }

    // Use the actor's status check method
    return await rateLimiter.isHealthy()
}

private func getDatabaseConnectionStats(_ app: Application) async -> DatabaseConnectionStats? {
    // Fluent doesn't expose connection pool stats directly
    // Return nil or implement custom tracking
    return nil
}

private func getUptime(app: Application) -> TimeInterval {
    guard let startTime = app.storage[ServerStartTimeKey.self] else {
        return 0
    }
    return Date().timeIntervalSince(startTime)
}

private func formatUptime(app: Application) -> String {
    let uptime = getUptime(app: app)
    let days = Int(uptime / 86400)
    let hours = Int((uptime.truncatingRemainder(dividingBy: 86400)) / 3600)
    let minutes = Int((uptime.truncatingRemainder(dividingBy: 3600)) / 60)
    let seconds = Int(uptime.truncatingRemainder(dividingBy: 60))

    if days > 0 {
        return "\(days)d \(hours)h \(minutes)m"
    } else if hours > 0 {
        return "\(hours)h \(minutes)m \(seconds)s"
    } else if minutes > 0 {
        return "\(minutes)m \(seconds)s"
    } else {
        return "\(seconds)s"
    }
}

// MARK: - Response Models

enum HealthStatus: String, Content {
    case healthy
    case degraded
    case unhealthy
}

enum ServiceStatus: String, Content {
    case up
    case down
    case notConfigured = "not_configured"
}

struct EnhancedHealthResponse: Content {
    let status: String
    let timestamp: String
    let version: String
    let uptime: TimeInterval
    let services: Services

    struct Services: Content {
        let database: ServiceInfo
        let email: ServiceInfo
        let redis: ServiceInfo
    }

    struct ServiceInfo: Content {
        let status: ServiceStatus
    }
}

struct ReadinessResponse: Content {
    let ready: Bool
    let checks: Checks

    struct Checks: Content {
        let database: Bool
        let redis: Bool
        let migrations: Bool
    }
}

struct LivenessResponse: Content {
    let alive: Bool
    let pid: Int32
    let timestamp: String
}

struct DetailedHealthResponse: Content {
    let status: String
    let timestamp: String
    let version: String
    let environment: String
    let uptime: TimeInterval
    let uptimeFormatted: String
    let responseTimeMs: Double
    let services: DetailedServices
    let features: FeatureFlags

    struct DetailedServices: Content {
        let database: DatabaseStatus
        let email: EmailStatus
        let redis: RedisStatus
    }

    struct DatabaseStatus: Content {
        let status: ServiceStatus
        let latencyMs: Double
        let connections: DatabaseConnectionStats?
    }

    struct EmailStatus: Content {
        let status: ServiceStatus
        let provider: String
    }

    struct RedisStatus: Content {
        let status: ServiceStatus
        let latencyMs: Double?
    }

    struct FeatureFlags: Content {
        let emailVerification: Bool
        let rateLimiting: Bool
        let redisRateLimiting: Bool
        let tokenBlacklist: Bool
        let httpsRedirect: Bool
    }
}

struct DatabaseConnectionStats: Content {
    let active: Int
    let idle: Int
    let max: Int
}

// MARK: - App Version

enum AppVersion {
    static let current = "0.3.1"
}

// Note: RedisRateLimiterKey is defined in Services/RedisRateLimiter.swift
