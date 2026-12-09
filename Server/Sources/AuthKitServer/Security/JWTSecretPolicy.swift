import Foundation

/// The JWT signing secret a server should use, after the policy has checked it.
///
/// Carries an optional warning so the caller can log a development-only notice
/// without ever exposing the secret itself.
public struct JWTSecretResolution: Equatable, Sendable {
    /// The secret to sign and verify tokens with.
    public let secret: String
    /// A notice to log, or nil when the secret raised no concern. Never contains the secret.
    public let warning: String?
    /// Whether no secret was configured and the development fallback was used.
    public let usedDevelopmentFallback: Bool

    public init(secret: String, warning: String? = nil, usedDevelopmentFallback: Bool = false) {
        self.secret = secret
        self.warning = warning
        self.usedDevelopmentFallback = usedDevelopmentFallback
    }
}

/// Why a JWT secret was rejected.
///
/// No case carries the secret, so the errors and their descriptions are safe to log.
public enum JWTSecretError: Error, Equatable, Sendable, LocalizedError {
    /// No secret was configured, or it was only whitespace.
    case missingOrBlank(environment: String)
    /// The secret is a well-known placeholder or default.
    case placeholder(environment: String)
    /// The secret is shorter than the policy allows.
    case tooWeak(environment: String, minimumLength: Int)

    public var errorDescription: String? {
        switch self {
        case .missingOrBlank(let environment):
            return "JWT_SECRET is unset or blank in '\(environment)'. A strong secret is required outside development."
        case .placeholder(let environment):
            return "JWT_SECRET in '\(environment)' is a known placeholder/default value. Set a strong, unique secret."
        case .tooWeak(let environment, let minimumLength):
            return "JWT_SECRET in '\(environment)' is too weak (minimum \(minimumLength) characters). Set a strong, unique secret."
        }
    }
}

/// Decides whether a configured JWT signing secret is safe to start a server with.
///
/// Outside development, a missing, blank, placeholder or short secret is
/// rejected, so a misconfigured deployment fails at startup instead of signing
/// tokens with a guessable key. In development the same conditions only produce
/// a warning, and a missing secret falls back to ``developmentFallback``, so
/// local work needs no configuration.
///
/// The policy has no framework dependency. Pass the environment's name and
/// whether it is development:
///
/// ```swift
/// let resolution = try JWTSecretPolicy.standard.resolve(
///     rawValue: Environment.get("JWT_SECRET"),
///     environmentName: app.environment.name,
///     isDevelopment: app.environment == .development
/// )
/// if let warning = resolution.warning { app.logger.warning("\(warning)") }
/// ```
public struct JWTSecretPolicy: Sendable {
    /// The shortest secret accepted outside development, in characters.
    public var minimumLength: Int
    /// The secret used in development when none is configured.
    public var developmentFallback: String
    /// Extra values to treat as placeholders, on top of ``knownPlaceholders``.
    public var additionalPlaceholders: Set<String>

    public init(
        minimumLength: Int = 32,
        developmentFallback: String = "development-secret-change-in-production",
        additionalPlaceholders: Set<String> = []
    ) {
        self.minimumLength = minimumLength
        self.developmentFallback = developmentFallback
        self.additionalPlaceholders = Set(additionalPlaceholders.map { $0.lowercased() })
    }

    /// The default policy: at least 32 characters and no known placeholder.
    public static let standard = JWTSecretPolicy()

    /// Placeholder, default and example values that are never acceptable outside development.
    ///
    /// Compared case-insensitively. Several are long enough to pass a length
    /// check on their own, which is why they are listed.
    public static let knownPlaceholders: Set<String> = [
        "development-secret-change-in-production",
        "your-256-bit-secret-key-for-development-only",
        "your-secret-key-here-change-in-production",
        "your-secret-key-here",
        "your-secure-production-jwt-secret-minimum-32-chars",
        "development-secret",
        "development_secret",
        "dev-secret",
        "change-me",
        "changeme",
        "change-me-in-production",
        "change_me",
        "change_me_in_production",
        "your-secret-here",
        "your-shared-secret-with-auth-server",
        "your_secret_here",
        "your-secret",
        "secret",
        "password",
        "jwt-secret",
        "jwt_secret",
        "jwtsecret",
        "supersecret",
        "secret-key",
        "secret_key",
        "replace-me",
        "replace_me",
        "placeholder",
        "example-secret",
        "example_secret",
        "test-secret",
        "test_secret",
        "secret-here",
        "secret_here",
    ]

    /// Resolves and validates the JWT secret.
    ///
    /// - Parameters:
    ///   - rawValue: The configured secret, usually the `JWT_SECRET` environment
    ///     variable. Surrounding whitespace is ignored.
    ///   - environmentName: The environment's name, used only in error messages.
    ///   - isDevelopment: Whether to warn instead of reject.
    /// - Returns: The secret to use, with a warning when it is only acceptable in development.
    /// - Throws: ``JWTSecretError`` outside development for a missing, blank,
    ///   placeholder or short secret.
    public func resolve(
        rawValue: String?,
        environmentName: String,
        isDevelopment: Bool
    ) throws -> JWTSecretResolution {
        let trimmed = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines)

        guard let secret = trimmed, !secret.isEmpty else {
            guard isDevelopment else {
                throw JWTSecretError.missingOrBlank(environment: environmentName)
            }
            return JWTSecretResolution(
                secret: developmentFallback,
                warning: "JWT_SECRET not set - using development default. Set this in production!",
                usedDevelopmentFallback: true
            )
        }

        if isKnownPlaceholder(secret) {
            guard isDevelopment else {
                throw JWTSecretError.placeholder(environment: environmentName)
            }
            return JWTSecretResolution(
                secret: secret,
                warning: "JWT_SECRET is a known placeholder/default value; acceptable in development only."
            )
        }

        if secret.count < minimumLength {
            guard isDevelopment else {
                throw JWTSecretError.tooWeak(environment: environmentName, minimumLength: minimumLength)
            }
            return JWTSecretResolution(
                secret: secret,
                warning: "JWT_SECRET is shorter than \(minimumLength) characters; acceptable in development only."
            )
        }

        return JWTSecretResolution(secret: secret)
    }

    /// Whether `secret` is a known or additional placeholder, ignoring case.
    public func isKnownPlaceholder(_ secret: String) -> Bool {
        let normalized = secret.lowercased()
        return Self.knownPlaceholders.contains(normalized) || additionalPlaceholders.contains(normalized)
    }
}
