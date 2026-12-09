@main
enum VaporServer {
    static func main() async throws {
        try await MainApp.main()
    }
}

import Fluent
import FluentSQLiteDriver
import FluentPostgresDriver
import JWT
import Redis
import Vapor

// MARK: - Application Setup

struct ServerStartTimeKey: StorageKey {
    typealias Value = Date
}

enum MainApp {
    static func main() async throws {
        var env = try Environment.detect()
        try LoggingSystem.bootstrap(from: &env)
        let app = try await Application.make(env)

        // Register custom commands
        app.asyncCommands.use(ValidateCommand(), as: "validate")

        // Configure application
        try await configure(app)

        // Configure graceful shutdown using Vapor's lifecycle
        configureGracefulShutdown(app)

        // Start the app
        try await app.execute()
    }
}

// MARK: - Graceful Shutdown

/// Configures graceful shutdown handling for zero-downtime deployments.
///
/// Vapor handles SIGTERM and SIGINT signals automatically. This function
/// adds custom lifecycle hooks for cleanup tasks.
///
/// Shutdown process:
/// 1. Signal received (SIGTERM/SIGINT)
/// 2. Vapor stops accepting new connections
/// 3. In-flight requests complete (up to server timeout)
/// 4. willShutdown lifecycle hooks run
/// 5. Database connections close
/// 6. Process exits
private func configureGracefulShutdown(_ app: Application) {
    // Get shutdown grace period from environment (default: 30 seconds)
    let gracePeriodSeconds = Environment.get("SHUTDOWN_GRACE_PERIOD_SECONDS")
        .flatMap(Int64.init) ?? 30
    let gracePeriod = TimeAmount.seconds(gracePeriodSeconds)

    // Configure server shutdown timeout
    app.http.server.configuration.shutdownTimeout = gracePeriod

    // Register lifecycle handler for cleanup tasks
    app.lifecycle.use(GracefulShutdownHandler())

    app.logger.info("[VaporServer] Graceful shutdown configured (grace period: \(gracePeriod))")
}

/// Lifecycle handler for graceful shutdown tasks
struct GracefulShutdownHandler: LifecycleHandler {
    func willBoot(_ app: Application) throws {
        app.logger.debug("[Lifecycle] Application booting...")
    }

    func didBoot(_ app: Application) throws {
        app.logger.info("[Lifecycle] Application started successfully")
    }

    func shutdown(_ app: Application) {
        app.logger.info("[Lifecycle] Shutdown initiated - cleaning up...")

        // Log shutdown reason
        app.logger.info("[Lifecycle] Closing database connections...")
        app.logger.info("[Lifecycle] Shutdown complete")
    }
}

func configure(_ app: Application) async throws {
    // Store server start time
    app.storage[ServerStartTimeKey.self] = Date()
    
    // Configure server
    app.http.server.configuration.hostname = Environment.get("SERVER_HOST") ?? "127.0.0.1"
    app.http.server.configuration.port = Environment.get("SERVER_PORT").flatMap(Int.init) ?? 8080
    
    // Configure database
    try configureDatabase(app)
    
    // Configure JWT
    try await app.configureJWT()
    
    // Configure email service
    try app.configureEmailService()
    
    // Configure middleware (order matters!)
    // 1. HTTPS redirect must come first
    app.middleware.use(HTTPSRedirectMiddleware(environment: app.environment))
    // 2. Request timeout (early to prevent hanging requests)
    app.configureRequestTimeout()
    // 3. Request logging (supports LOG_FORMAT=json for log aggregation)
    let logFormat = LogFormat.current
    app.middleware.use(RequestLoggingMiddleware(format: logFormat))
    if logFormat == .json {
        app.logger.info("[VaporServer] JSON logging enabled - logs will be machine-parseable")
    }
    // 4. Security headers
    app.middleware.use(SecurityHeadersMiddleware())
    // 5. File serving
    app.middleware.use(FileMiddleware(publicDirectory: app.directory.publicDirectory))
    
    // Configure CORS
    let corsConfiguration = CORSMiddleware.Configuration(
        allowedOrigin: .custom(Environment.get("CORS_ALLOWED_ORIGINS") ?? "http://localhost:3000"),
        allowedMethods: [.GET, .POST, .PUT, .OPTIONS, .DELETE, .PATCH],
        allowedHeaders: [.accept, .authorization, .contentType, .origin, .xRequestedWith, .userAgent, .accessControlAllowOrigin]
    )
    app.middleware.use(CORSMiddleware(configuration: corsConfiguration))
    
    // Configure error handling
    app.middleware.use(ErrorMiddleware.default(environment: app.environment))
    
    // Configure Redis rate limiting (falls back to database if not configured)
    try app.configureRedisRateLimiting()

    // Configure token blacklist (requires Redis)
    app.configureTokenBlacklist()

    // Configure database rate limiting cleanup (for fallback)
    app.configureRateLimiting()
    
    // Configure routes
    try routes(app)
    
    // Run migrations
    try await runMigrations(app)
    
    // Print startup info
    printStartupInfo(app)
}

// MARK: - Database Configuration

func configureDatabase(_ app: Application) throws {
    if app.environment == .production {
        // Use PostgreSQL in production
        guard let databaseURL = Environment.get("DATABASE_URL") else {
            throw Abort(.internalServerError, reason: "DATABASE_URL not set")
        }

        // Parse configuration from environment or use sensible defaults
        let maxConnections = Environment.get("DATABASE_MAX_CONNECTIONS").flatMap(Int.init) ?? 16
        let connectionTimeout = Environment.get("DATABASE_CONNECTION_TIMEOUT").flatMap(Int.init) ?? 10

        try app.databases.use(
            .postgres(
                url: databaseURL,
                maxConnectionsPerEventLoop: maxConnections,
                connectionPoolTimeout: .seconds(Int64(connectionTimeout))
            ),
            as: .psql
        )

        app.logger.info("[VaporServer] PostgreSQL configured: max \(maxConnections) connections, \(connectionTimeout)s timeout")
    } else {
        // Use SQLite in development
        app.databases.use(.sqlite(.file("db.sqlite")), as: .sqlite)
    }
}

// MARK: - Migrations

func runMigrations(_ app: Application) async throws {
    // Add migrations
    app.migrations.add(CreateUsers())
    app.migrations.add(CreateRateLimits())
    app.migrations.add(CreateRefreshTokens())
    
    // Add seed data in development
    if app.environment != .production {
        app.migrations.add(SeedAdminUser())
    }
    
    // Run migrations automatically
    try await app.autoMigrate()
}

// MARK: - Routes

func routes(_ app: Application) throws {
    app.get { _ async -> Response in
        let html = """
        <!DOCTYPE html>
        <html lang="en">
        <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <title>botsworth.ai</title>
            <style>
                :root { color-scheme: dark; }
                body {
                    display: grid;
                    min-height: 100vh;
                    min-height: 100dvh;
                    margin: 0;
                    place-items: center;
                    background: #10100f;
                    color: #f7f4ed;
                    font: 600 clamp(1.5rem, 4vw, 2.25rem) system-ui, sans-serif;
                    letter-spacing: -0.03em;
                }
            </style>
        </head>
        <body>
            <main>botsworth.ai</main>
        </body>
        </html>
        """
        var headers = HTTPHeaders()
        headers.contentType = HTTPMediaType(
            type: "text",
            subType: "html",
            parameters: ["charset": "utf-8"]
        )
        return Response(status: .ok, headers: headers, body: .init(string: html))
    }

    // Register enhanced health check routes
    try registerHealthRoutes(app)

    // Register Prometheus metrics endpoint
    try registerMetricsRoutes(app)

    // Register server discovery endpoint
    try registerDiscoveryRoutes(app)

    // API Documentation endpoints (disabled in production by default)
    // Set ENABLE_DOCS=true in production to enable (requires authentication)
    let docsEnabled = app.environment != .production || Environment.get("ENABLE_DOCS") == "true"

    if docsEnabled {
        // If enabled in production, require authentication
        let docsRoutes: RoutesBuilder = app.environment == .production
            ? app.grouped(JWTBearerAuthenticator()).grouped(User.guardMiddleware())
            : app

        docsRoutes.get("docs", "openapi.yaml") { req async throws -> Response in
            let openAPIPath = req.application.directory.workingDirectory + "Resources/openapi.yaml"
            guard let data = FileManager.default.contents(atPath: openAPIPath) else {
                throw Abort(.notFound, reason: "OpenAPI specification not found")
            }
            var headers = HTTPHeaders()
            headers.contentType = HTTPMediaType(type: "application", subType: "x-yaml")
            return Response(status: .ok, headers: headers, body: .init(data: data))
        }

        docsRoutes.get("docs") { req async throws -> Response in
            // Return a simple HTML page that loads Swagger UI
            let html = """
            <!DOCTYPE html>
            <html>
            <head>
                <title>AuthKit Server API Documentation</title>
                <link rel="stylesheet" type="text/css" href="https://unpkg.com/swagger-ui-dist@5/swagger-ui.css">
            </head>
            <body>
                <div id="swagger-ui"></div>
                <script src="https://unpkg.com/swagger-ui-dist@5/swagger-ui-bundle.js"></script>
                <script>
                    SwaggerUIBundle({
                        url: '/docs/openapi.yaml',
                        dom_id: '#swagger-ui',
                        presets: [SwaggerUIBundle.presets.apis, SwaggerUIBundle.SwaggerUIStandalonePreset],
                        layout: "BaseLayout"
                    });
                </script>
            </body>
            </html>
            """
            var headers = HTTPHeaders()
            headers.contentType = .html
            return Response(status: .ok, headers: headers, body: .init(string: html))
        }

        if app.environment == .production {
            app.logger.warning("[VaporServer] ⚠️  API documentation enabled in PRODUCTION")
            app.logger.warning("[VaporServer]    /docs endpoint requires authentication")
        }
    } else {
        app.logger.info("[VaporServer] API documentation disabled in production")
    }
    
    // Auth routes
    try app.register(collection: AuthController())
    
    // Admin routes
    try app.register(collection: AdminController())
    
    // Legacy protected API routes (for backward compatibility)
    let protected = app.grouped(JWTBearerAuthenticator())
        .grouped(User.guardMiddleware())
    
    protected.get("api", "profile") { req async throws -> User in
        let user = try req.auth.require(User.self)
        return user
    }
    
    protected.get("api", "data") { req async throws -> APIResponse in
        let user = try req.auth.require(User.self)
        return APIResponse(
            message: "This is protected data from the API",
            user_id: user.id!,
            timestamp: Date()
        )
    }
    
    protected.post("api", "data") { req async throws -> APIResponse in
        let user = try req.auth.require(User.self)
        return APIResponse(
            message: "Data created successfully",
            user_id: user.id!,
            timestamp: Date()
        )
    }
}

// MARK: - Startup Info

func printStartupInfo(_ app: Application) {
    let serverURL = "http://\(app.http.server.configuration.hostname):\(app.http.server.configuration.port)"

    let emailStatus = app.isEmailServiceConfigured ? "SMTP ✓" : "Mock (dev only)"
    let redisStatus = app.isRedisRateLimitingEnabled ? "Redis ✓" : "Database (fallback)"

    print("""

    🚀 Vapor Authentication Server
    ==============================
    Environment: \(app.environment)
    Server: \(serverURL)
    Database: \(app.environment == .production ? "PostgreSQL" : "SQLite")
    JWT: Configured ✓
    Email: \(emailStatus)
    Rate Limiting: \(redisStatus)
    
    📋 Authentication Endpoints:
      POST   /auth/register         - Register new user
      POST   /auth/login           - Login (also /login for legacy)
      POST   /auth/refresh         - Refresh access token
      GET    /auth/verify-email/:token - Verify email address
      POST   /auth/forgot-password - Request password reset
      POST   /auth/reset-password  - Reset password with token
      GET    /verify               - Validate token (legacy)
    
    🔐 Protected Endpoints:
      GET    /profile              - Get current user profile
      POST   /logout               - Logout and revoke tokens
      POST   /change-password      - Change password
      GET    /api/profile          - Legacy profile endpoint
      GET    /api/data             - Legacy data endpoint
      POST   /api/data             - Legacy data creation
    
    👮 Admin Endpoints:
      GET    /admin/users          - List all users
      GET    /admin/users/:id      - Get user details
      PATCH  /admin/users/:id      - Update user
      DELETE /admin/users/:id      - Delete user
      POST   /admin/users/:id/unlock - Unlock user account
      POST   /admin/users/:id/verify-email - Manually verify email
      GET    /admin/stats          - System statistics
    
    💡 Test Credentials (Development):
      Admin: admin@example.com / admin123
      User:  user@example.com / password123
    
    🏥 Health & Metrics Endpoints:
      GET    /health               - Basic health check
      GET    /health/ready         - Kubernetes readiness probe
      GET    /health/live          - Kubernetes liveness probe
      GET    /health/detailed      - Detailed diagnostics (admin)
      GET    /metrics              - Prometheus metrics

    📚 Documentation:
      GET    /docs                 - Swagger UI
      GET    /docs/openapi.yaml    - OpenAPI specification

    🔧 Environment Variables:
      SERVER_HOST, SERVER_PORT     - Server configuration
      DATABASE_URL                 - PostgreSQL connection (production)
      JWT_SECRET                   - JWT signing key (required)
      CORS_ALLOWED_ORIGINS        - CORS configuration
      ROTATE_REFRESH_TOKENS       - Enable refresh token rotation
      REDIS_URL                   - Redis for rate limiting (e.g., redis://localhost:6379)
      SMTP_HOST, SMTP_PORT        - Email server
      SMTP_USERNAME, SMTP_PASSWORD - Email credentials
      SMTP_FROM_EMAIL, SMTP_FROM_NAME - Email sender
      BASE_URL                    - Base URL for email links
      LOG_FORMAT                  - Logging format (text|json)
      SHUTDOWN_GRACE_PERIOD_SECONDS - Graceful shutdown timeout
    
    """)
}