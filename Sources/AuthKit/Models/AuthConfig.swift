import Foundation

public struct AuthConfig: Sendable {
    public let baseURL: URL
    public let endpoints: AuthEndpoints

    /// Optional custom response mapping configuration
    ///
    /// When set, AuthKit will use the configured paths to parse API responses.
    /// This allows AuthKit to work with any API structure by specifying where
    /// to find tokens, user data, etc. in the response JSON.
    ///
    /// Example:
    /// ```swift
    /// let config = try AuthConfig(
    ///     baseURL: URL(string: "https://api.example.com")!,
    ///     endpoints: .default,
    ///     responseMapping: ResponseMappingConfiguration(
    ///         login: LoginResponseMapping(
    ///             tokenPath: "data.jwt_token",
    ///             userIdPath: "data.user.id"
    ///         )
    ///     )
    /// )
    /// ```
    ///
    /// If not set, AuthKit will attempt to parse responses using standard formats
    /// (OAuth and Ruby server formats).
    public let responseMapping: ResponseMappingConfiguration?

    /// The JSON bodies sent with registration, refresh and password requests.
    ///
    /// Defaults to ``AuthRequestBodyMapping/authKit``. Use
    /// ``AuthRequestBodyMapping/vaporServer`` for AuthKit's own Vapor server.
    public let requestBodies: AuthRequestBodyMapping

    /// How a successful token validation response is interpreted.
    ///
    /// Defaults to ``TokenValidationRule/validUnlessDenied``.
    public let tokenValidation: TokenValidationRule

    public init(
        baseURL: URL,
        endpoints: AuthEndpoints = .default,
        responseMapping: ResponseMappingConfiguration? = nil,
        requestBodies: AuthRequestBodyMapping = .authKit,
        tokenValidation: TokenValidationRule = .validUnlessDenied
    ) throws {
        self.baseURL = baseURL
        self.endpoints = endpoints
        self.responseMapping = responseMapping
        self.requestBodies = requestBodies
        self.tokenValidation = tokenValidation
        try validate()
    }

    /// Get the full URL for a given endpoint
    ///
    /// The endpoint is appended to the base URL's path, so `login` and `/login`
    /// both resolve to `<baseURL>/login`, whether or not the base URL has a path
    /// of its own.
    public func url(for endpoint: String) -> URL? {
        let relative = endpoint.hasPrefix("/") ? String(endpoint.dropFirst()) : endpoint
        guard !relative.isEmpty else { return nil }
        return baseURL.appendingPathComponent(relative)
    }

    /// Validate the configuration to ensure it's properly set up
    public func validate() throws {
        // Validate base URL scheme
        guard let scheme = baseURL.scheme?.lowercased() else {
            throw AuthError.configurationError("Base URL must have a valid scheme")
        }

        guard scheme == "https" || scheme == "http" else {
            throw AuthError.configurationError("Base URL scheme must be http or https")
        }

        // Require HTTPS in production (allow localhost for development)
        if scheme == "http" && baseURL.host != "localhost" && baseURL.host != "127.0.0.1" {
            throw AuthError.configurationError("HTTPS is required for production URLs")
        }

        // Validate base URL has a host
        guard baseURL.host != nil else {
            throw AuthError.configurationError("Base URL must have a valid host")
        }

        for (name, endpoint) in endpoints.configured {
            try Self.validate(endpoint: endpoint, name: name)
        }
    }

    /// Checks that an endpoint is a plain path relative to the base URL.
    ///
    /// A leading `/` is optional. Empty segments, `.` and `..` segments, query
    /// strings, fragments and absolute URLs are rejected, because the endpoint is
    /// appended to the base URL as path components.
    private static func validate(endpoint: String, name: String) throws {
        func invalid(_ reason: String) -> AuthError {
            .configurationError("The \(name) endpoint \(reason) - invalid: \(endpoint)")
        }

        guard endpoint == endpoint.trimmingCharacters(in: .whitespacesAndNewlines) else {
            throw invalid("cannot start or end with whitespace")
        }
        guard !endpoint.contains("://") else {
            throw invalid("must be a path, not an absolute URL")
        }
        guard !endpoint.contains("?"), !endpoint.contains("#") else {
            throw invalid("cannot contain a query or fragment")
        }

        let relative = endpoint.hasPrefix("/") ? String(endpoint.dropFirst()) : endpoint
        guard !relative.isEmpty else {
            throw invalid("cannot be empty")
        }

        let segments = relative.split(separator: "/", omittingEmptySubsequences: false)
        let trailingSlashAllowed = segments.last == "" ? segments.dropLast() : segments[...]
        guard !trailingSlashAllowed.contains("") else {
            throw invalid("cannot contain '//'")
        }
        guard !segments.contains(".."), !segments.contains(".") else {
            throw invalid("cannot contain '.' or '..' segments")
        }
    }
}

/// How `AuthClient.validateToken` reads a 2xx validation response.
public enum TokenValidationRule: Equatable, Sendable {
    /// The token is valid unless the body says `"valid": false`. A body without
    /// the field, such as `{}`, confirms the token. Suits servers that signal
    /// validity by status code alone.
    case validUnlessDenied
    /// The body must contain a boolean `valid` field, and the token is valid only
    /// when it is `true`. A body without the field is a decoding error, so an
    /// unexpected response can never be mistaken for confirmation.
    case requiresValidField
}

public struct AuthEndpoints: Equatable, Sendable {
    public let login: String
    public let register: String
    public let refresh: String
    public let logout: String
    public let validate: String
    public let profile: String?
    public let adminUsers: String?
    public let verifyEmail: String?
    public let resendVerification: String?
    public let forgotPassword: String?
    public let resetPassword: String?
    public let changePassword: String?

    public init(
        login: String = "/auth/login",
        register: String = "/auth/register",
        refresh: String = "/auth/refresh",
        logout: String = "/auth/logout",
        validate: String = "/auth/validate",
        profile: String? = nil,
        adminUsers: String? = nil,
        verifyEmail: String? = nil,
        resendVerification: String? = nil,
        forgotPassword: String? = nil,
        resetPassword: String? = nil,
        changePassword: String? = nil
    ) {
        self.login = login
        self.register = register
        self.refresh = refresh
        self.logout = logout
        self.validate = validate
        self.profile = profile
        self.adminUsers = adminUsers
        self.verifyEmail = verifyEmail
        self.resendVerification = resendVerification
        self.forgotPassword = forgotPassword
        self.resetPassword = resetPassword
        self.changePassword = changePassword
    }

    /// Every configured endpoint with its name, required ones first.
    var configured: [(name: String, endpoint: String)] {
        let required = [
            ("login", login), ("register", register), ("refresh", refresh),
            ("logout", logout), ("validate", validate),
        ]
        let optional: [(String, String?)] = [
            ("profile", profile), ("adminUsers", adminUsers), ("verifyEmail", verifyEmail),
            ("resendVerification", resendVerification), ("forgotPassword", forgotPassword),
            ("resetPassword", resetPassword), ("changePassword", changePassword),
        ]
        return required.map { (name: $0.0, endpoint: $0.1) }
            + optional.compactMap { entry in entry.1.map { (name: entry.0, endpoint: $0) } }
    }

    /// The routes of AuthKit's own Vapor server (`Server/`).
    public static let vaporServer = AuthEndpoints(
        login: "/auth/login",
        register: "/auth/register",
        refresh: "/auth/refresh",
        logout: "/logout",
        validate: "/verify",
        profile: "/profile",
        adminUsers: "/admin/users",
        forgotPassword: "/auth/forgot-password",
        resetPassword: "/auth/reset-password",
        changePassword: "/change-password"
    )

    public static let `default` = AuthEndpoints(
        verifyEmail: "/auth/verify-email",
        resendVerification: "/auth/resend-verification",
        forgotPassword: "/auth/forgot-password",
        resetPassword: "/auth/reset-password",
        changePassword: "/auth/change-password"
    )
}

