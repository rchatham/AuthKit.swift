import AuthKit
import Foundation

/// An ``AuthClientProtocol`` fake whose core operations are scripted with closures.
///
/// Every call is recorded before its handler runs, so a test can suspend inside a
/// handler and still observe that the call started. Operations without a handler
/// use a harmless default: `login` and `register` return ``defaultToken``,
/// `refreshToken` and `validateToken` succeed, and `logout` does nothing. The
/// optional operations keep AuthKit's "not supported" defaults.
///
/// ```swift
/// let client = ScriptedAuthClient(
///     refresh: { old in AuthToken(accessToken: "next", refreshToken: old.refreshToken) }
/// )
/// let manager = AuthManager(client: client, storage: InMemoryTokenStorage())
/// ```
public actor ScriptedAuthClient: AuthClientProtocol {
    public typealias LoginHandler = @Sendable (AuthCredentials) async throws -> AuthToken
    public typealias RegisterHandler = @Sendable (AuthRegistration) async throws -> AuthToken
    public typealias RefreshHandler = @Sendable (AuthToken) async throws -> AuthToken
    public typealias LogoutHandler = @Sendable (AuthToken) async throws -> Void
    public typealias ValidateHandler = @Sendable (AuthToken) async throws -> Bool

    /// The token returned by `login` and `register` when no handler is set.
    public static let defaultToken = AuthToken(
        accessToken: "scripted-access",
        refreshToken: "scripted-refresh",
        expiresIn: 3600
    )

    /// Credentials passed to `login`, oldest first.
    public private(set) var loginCalls: [AuthCredentials] = []
    /// Registrations passed to `register`, oldest first.
    public private(set) var registerCalls: [AuthRegistration] = []
    /// Tokens passed to `refreshToken`, oldest first.
    public private(set) var refreshCalls: [AuthToken] = []
    /// Tokens passed to `logout`, oldest first.
    public private(set) var logoutCalls: [AuthToken] = []
    /// Tokens passed to `validateToken`, oldest first.
    public private(set) var validateCalls: [AuthToken] = []

    private var loginHandler: LoginHandler?
    private var registerHandler: RegisterHandler?
    private var refreshHandler: RefreshHandler?
    private var logoutHandler: LogoutHandler?
    private var validateHandler: ValidateHandler?

    /// Creates a client. Pass a handler only for the operations a test cares about.
    public init(
        login: LoginHandler? = nil,
        register: RegisterHandler? = nil,
        refresh: RefreshHandler? = nil,
        logout: LogoutHandler? = nil,
        validate: ValidateHandler? = nil
    ) {
        loginHandler = login
        registerHandler = register
        refreshHandler = refresh
        logoutHandler = logout
        validateHandler = validate
    }

    /// Replaces the `login` handler; nil restores the default.
    public func setLogin(_ handler: LoginHandler?) { loginHandler = handler }
    /// Replaces the `register` handler; nil restores the default.
    public func setRegister(_ handler: RegisterHandler?) { registerHandler = handler }
    /// Replaces the `refreshToken` handler; nil restores the default.
    public func setRefresh(_ handler: RefreshHandler?) { refreshHandler = handler }
    /// Replaces the `logout` handler; nil restores the default.
    public func setLogout(_ handler: LogoutHandler?) { logoutHandler = handler }
    /// Replaces the `validateToken` handler; nil restores the default.
    public func setValidate(_ handler: ValidateHandler?) { validateHandler = handler }

    public func login(credentials: AuthCredentials) async throws -> AuthToken {
        loginCalls.append(credentials)
        guard let loginHandler else { return Self.defaultToken }
        return try await loginHandler(credentials)
    }

    public func register(registration: AuthRegistration) async throws -> AuthToken {
        registerCalls.append(registration)
        guard let registerHandler else { return Self.defaultToken }
        return try await registerHandler(registration)
    }

    public func refreshToken(_ token: AuthToken) async throws -> AuthToken {
        refreshCalls.append(token)
        guard let refreshHandler else { return token }
        return try await refreshHandler(token)
    }

    public func logout(token: AuthToken) async throws {
        logoutCalls.append(token)
        try await logoutHandler?(token)
    }

    public func validateToken(_ token: AuthToken) async throws -> Bool {
        validateCalls.append(token)
        guard let validateHandler else { return true }
        return try await validateHandler(token)
    }
}
