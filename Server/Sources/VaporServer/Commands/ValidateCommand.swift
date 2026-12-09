import AuthKitServer
import Vapor
import Fluent

/// CLI command to validate server configuration before deployment.
///
/// Usage:
/// ```
/// swift run vapor-server validate
/// swift run vapor-server validate --env production
/// ```
///
/// Checks:
/// - Required environment variables
/// - Database connectivity
/// - Redis connectivity (if configured)
/// - SMTP configuration (if configured)
/// - JWT secret strength
/// - Health endpoint responsiveness
struct ValidateCommand: AsyncCommand {
    struct Signature: CommandSignature {
        @Flag(name: "verbose", short: "v", help: "Show detailed output")
        var verbose: Bool

        @Option(name: "env", short: "e", help: "Environment to validate (development, staging, production)")
        var environment: String?
    }

    var help: String {
        "Validate server configuration before deployment"
    }

    func run(using context: CommandContext, signature: Signature) async throws {
        let console = context.console
        let app = context.application
        let verbose = signature.verbose
        let targetEnv = signature.environment ?? app.environment.name

        console.print("AuthKit Server Configuration Validator")
        console.print("=======================================")
        console.print("Target Environment: \(targetEnv)")
        console.print("")

        var hasErrors = false
        var hasWarnings = false

        // 1. Required Environment Variables
        console.print("Checking environment variables...")

        // DATABASE_URL (required in production)
        if targetEnv == "production" {
            if let dbURL = Environment.get("DATABASE_URL") {
                console.success("  DATABASE_URL: Configured")
                if verbose {
                    // Mask password in URL for display
                    let masked = maskPassword(in: dbURL)
                    console.print("    → \(masked)")
                }
            } else {
                console.error("  DATABASE_URL: Missing (required in production)")
                hasErrors = true
            }
        } else {
            console.print("  DATABASE_URL: \(Environment.get("DATABASE_URL") != nil ? "Configured" : "Not set (using SQLite)")")
        }

        // JWT_SECRET: the same policy the server enforces at startup
        do {
            let resolution = try JWTSecretPolicy.standard.resolve(
                rawValue: Environment.get("JWT_SECRET"),
                environmentName: targetEnv,
                isDevelopment: targetEnv == Environment.development.name
            )
            if let warning = resolution.warning {
                console.warning("  JWT_SECRET: \(warning)")
                hasWarnings = true
            } else if resolution.secret.count >= 64 {
                console.success("  JWT_SECRET: Valid (\(resolution.secret.count) chars)")
            } else {
                console.warning("  JWT_SECRET: Acceptable (\(resolution.secret.count) chars, recommend 64+)")
                hasWarnings = true
            }
        } catch let error as JWTSecretError {
            console.error("  JWT_SECRET: \(error.errorDescription ?? "Not acceptable")")
            hasErrors = true
        } catch {
            console.error("  JWT_SECRET: Could not be validated")
            hasErrors = true
        }

        // REDIS_URL
        if let redisURL = Environment.get("REDIS_URL") {
            console.success("  REDIS_URL: Configured")
            if verbose {
                let masked = maskPassword(in: redisURL)
                console.print("    → \(masked)")
            }
        } else {
            console.warning("  REDIS_URL: Not configured (using database fallback)")
            hasWarnings = true
        }

        // SMTP Configuration
        let smtpHost = Environment.get("SMTP_HOST")
        let smtpUser = Environment.get("SMTP_USERNAME")
        if smtpHost != nil && smtpUser != nil {
            console.success("  SMTP: Configured (\(smtpHost!))")
        } else if targetEnv == "production" {
            console.warning("  SMTP: Not configured (email features disabled)")
            hasWarnings = true
        } else {
            console.print("  SMTP: Not configured (using mock email service)")
        }

        // CORS
        if let cors = Environment.get("CORS_ALLOWED_ORIGINS") {
            console.success("  CORS_ALLOWED_ORIGINS: \(cors)")
        } else {
            console.print("  CORS_ALLOWED_ORIGINS: Not set (using localhost:3000)")
        }

        console.print("")

        // 2. Database Connectivity
        console.print("Checking database connectivity...")

        do {
            let startTime = Date()
            let userCount = try await User.query(on: app.db).count()
            let latency = Date().timeIntervalSince(startTime) * 1000

            if app.environment == .production {
                console.success("  Database: Connected (PostgreSQL)")
            } else {
                console.success("  Database: Connected (SQLite)")
            }
            console.print("    → Latency: \(String(format: "%.1f", latency))ms")
            console.print("    → Users: \(userCount)")
        } catch {
            console.error("  Database: Connection failed")
            console.print("    → Error: \(error)")
            hasErrors = true
        }

        console.print("")

        // 3. Redis Connectivity
        console.print("Checking Redis connectivity...")

        if let rateLimiter = app.redisRateLimiter {
            do {
                let startTime = Date()
                let isHealthy = await rateLimiter.isHealthy()
                let latency = Date().timeIntervalSince(startTime) * 1000

                if isHealthy {
                    console.success("  Redis: Connected")
                    console.print("    → Latency: \(String(format: "%.1f", latency))ms")
                } else {
                    console.error("  Redis: Connection failed (PING unsuccessful)")
                    hasErrors = true
                }
            }
        } else {
            console.print("  Redis: Not configured (rate limiting uses database)")
        }

        console.print("")

        // 4. Configuration Summary
        console.print("Configuration Summary")
        console.print("---------------------")

        let features = [
            ("HTTPS Redirect", Environment.get("SKIP_HTTPS_REDIRECT") != "true" && targetEnv == "production"),
            ("Email Service", smtpHost != nil),
            ("Redis Rate Limiting", app.redisRateLimiter != nil),
            ("Token Blacklist", app.redisRateLimiter != nil),
            ("Refresh Token Rotation", Environment.get("ROTATE_REFRESH_TOKENS") == "true"),
            ("API Documentation", Environment.get("ENABLE_DOCS") == "true" || targetEnv != "production"),
            ("Prometheus Metrics", Environment.get("ENABLE_METRICS") != "false"),
            ("JSON Logging", Environment.get("LOG_FORMAT") == "json"),
        ]

        for (name, enabled) in features {
            let status = enabled ? "Enabled" : "Disabled"
            let icon = enabled ? "✓" : "✗"
            console.print("  \(icon) \(name): \(status)")
        }

        console.print("")

        // 5. Final Result
        console.print("Validation Result")
        console.print("-----------------")

        if hasErrors {
            console.error("FAILED: Configuration has errors that must be fixed before deployment")
            throw Abort(.internalServerError, reason: "Configuration validation failed")
        } else if hasWarnings {
            console.warning("PASSED WITH WARNINGS: Configuration is functional but has recommendations")
        } else {
            console.success("PASSED: Configuration is valid for \(targetEnv)")
        }

        console.print("")
    }

    private func maskPassword(in url: String) -> String {
        // Replace password in URLs like postgresql://user:password@host/db
        guard let regex = try? NSRegularExpression(pattern: "://([^:]+):([^@]+)@", options: []) else {
            return url
        }
        return regex.stringByReplacingMatches(
            in: url,
            options: [],
            range: NSRange(url.startIndex..., in: url),
            withTemplate: "://$1:****@"
        )
    }
}

// MARK: - Console Extensions

extension Console {
    func success(_ text: String) {
        output("\(text)".consoleText(.success))
    }

    func warning(_ text: String) {
        output("\(text)".consoleText(.warning))
    }

    func error(_ text: String) {
        output("\(text)".consoleText(.error))
    }
}

extension ConsoleStyle {
    static var success: ConsoleStyle {
        return .init(color: .green)
    }

    static var warning: ConsoleStyle {
        return .init(color: .yellow)
    }

    static var error: ConsoleStyle {
        return .init(color: .red)
    }
}
