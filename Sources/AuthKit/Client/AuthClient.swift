import Foundation

public protocol AuthClientProtocol {
    func login(credentials: AuthCredentials) async throws -> AuthToken
    func register(registration: AuthRegistration) async throws -> AuthToken
    func refreshToken(_ token: AuthToken) async throws -> AuthToken
    func logout(token: AuthToken) async throws
    func validateToken(_ token: AuthToken) async throws -> Bool
    func getProfile(token: AuthToken) async throws -> UserProfile
    func listUsers(token: AuthToken) async throws -> [UserProfile]

    /// Fetches the signed-in user's profile in the flexible ``AuthUserProfile`` shape.
    ///
    /// The default implementation bridges from ``getProfile(token:)``.
    func fetchUserProfile(token: AuthToken) async throws -> AuthUserProfile

    // Email Verification
    func verifyEmail(token: String) async throws -> VerifyEmailResponse
    func resendVerificationEmail(email: String) async throws -> ResendVerificationResponse

    // Password Management
    func forgotPassword(email: String) async throws -> ForgotPasswordResponse
    func resetPassword(token: String, newPassword: String) async throws -> ResetPasswordResponse
    func changePassword(token: AuthToken, currentPassword: String, newPassword: String) async throws -> ChangePasswordResponse
}

public class AuthClient: AuthClientProtocol {
    private let config: AuthConfig
    private let networkClient: NetworkClient

    public init(config: AuthConfig, networkClient: NetworkClient = URLSessionNetworkClient()) {
        self.config = config
        self.networkClient = networkClient
    }
    
    public convenience init(baseURL: URL, networkClient: NetworkClient = URLSessionNetworkClient()) throws {
        let config = try AuthConfig(baseURL: baseURL)
        self.init(config: config, networkClient: networkClient)
    }

    public func login(credentials: AuthCredentials) async throws -> AuthToken {
        guard let url = config.url(for: config.endpoints.login) else {
            throw AuthError.invalidURL
        }

        let body = try config.requestBodies.loginBody(credentials)
        return try await requestToken(url: url, body: body)
    }

    public func register(registration: AuthRegistration) async throws -> AuthToken {
        guard let url = config.url(for: config.endpoints.register) else {
            throw AuthError.invalidURL
        }

        let body = try config.requestBodies.registrationBody(registration)
        return try await requestToken(url: url, body: body)
    }

    public func refreshToken(_ token: AuthToken) async throws -> AuthToken {
        guard let refreshToken = token.refreshToken else {
            // If no refresh token, try to re-validate current token
            let isValid = try await validateToken(token)
            if isValid {
                return token  // Return existing token if still valid
            } else {
                throw AuthError.noToken
            }
        }

        guard let url = config.url(for: config.endpoints.refresh) else {
            throw AuthError.invalidURL
        }

        let body = try config.requestBodies.refreshBody(refreshToken: refreshToken)

        let jsonObject = try await requestJSONObject(url: url, method: .POST, body: body)
        let mapping = config.responseMapping?.tokenRefresh ?? .tolerant
        guard let refreshed = ResponseParser.parseAuthToken(from: jsonObject, using: mapping) else {
            throw AuthError.decodingError(MappedResponseError.tokenNotFound)
        }

        // A refresh response describes the new access token. Whatever it leaves
        // out still belongs to the session, so carry it over from the old token.
        return AuthToken(
            accessToken: refreshed.accessToken,
            refreshToken: refreshed.refreshToken ?? token.refreshToken,
            tokenType: refreshed.tokenType,
            expiresIn: refreshed.expiresIn,
            scope: refreshed.scope ?? token.scope,
            userId: token.userId
        )
    }

    public func logout(token: AuthToken) async throws {
        guard let url = config.url(for: config.endpoints.logout) else {
            throw AuthError.invalidURL
        }

        let headers = ["Authorization": token.authorizationHeader]

        let _: EmptyResponse = try await networkClient.request(
            url: url,
            method: .POST,
            headers: config.headers(headers),
            body: nil
        )
    }

    public func validateToken(_ token: AuthToken) async throws -> Bool {
        guard let url = config.url(for: config.endpoints.validate) else {
            throw AuthError.invalidURL
        }

        let headers = ["Authorization": token.authorizationHeader]

        // A 401 means invalid. A successful response means valid unless its body
        // says otherwise: servers such as AuthKit's own answer 200 {"valid": false}.
        do {
            let response: ValidationResponse = try await networkClient.request(
                url: url,
                method: .GET,
                headers: config.headers(headers),
                body: nil
            )
            if let valid = response.valid {
                return valid
            }
            switch config.tokenValidation {
            case .validUnlessDenied:
                return true
            case .requiresValidField:
                throw AuthError.decodingError(MappedResponseError.validFieldMissing)
            }
        } catch AuthError.unauthorized {
            return false
        }
    }
    
    public func getProfile(token: AuthToken) async throws -> UserProfile {
        guard let url = config.url(for: config.endpoints.profile ?? "/profile") else {
            throw AuthError.invalidURL
        }

        let headers = ["Authorization": token.authorizationHeader]

        let response: UserProfile = try await networkClient.request(
            url: url,
            method: .GET,
            headers: config.headers(headers),
            body: nil
        )
        
        return response
    }
    
    public func fetchUserProfile(token: AuthToken) async throws -> AuthUserProfile {
        guard let url = config.url(for: config.endpoints.profile ?? "/profile") else {
            throw AuthError.invalidURL
        }

        let headers = ["Authorization": token.authorizationHeader]

        guard let mapping = config.responseMapping?.userProfile else {
            return try await networkClient.request(url: url, method: .GET, headers: config.headers(headers), body: nil)
        }

        let json: JSONValue = try await networkClient.request(url: url, method: .GET, headers: config.headers(headers), body: nil)
        guard let object = json.foundationObject else {
            throw AuthError.decodingError(MappedResponseError.notAnObject)
        }
        guard let profile = ResponseParser.parseUserProfile(from: object, using: mapping) else {
            throw AuthError.decodingError(MappedResponseError.profileNotFound)
        }
        return profile
    }

    public func listUsers(token: AuthToken) async throws -> [UserProfile] {
        guard let url = config.url(for: config.endpoints.adminUsers ?? "/admin/users") else {
            throw AuthError.invalidURL
        }

        let headers = ["Authorization": token.authorizationHeader]

        let response: UserListResponse = try await networkClient.request(
            url: url,
            method: .GET,
            headers: config.headers(headers),
            body: nil
        )

        return response.users
    }

    // MARK: - Email Verification

    public func verifyEmail(token: String) async throws -> VerifyEmailResponse {
        guard let endpoint = config.endpoints.verifyEmail else {
            throw AuthError.configurationError("Email verification endpoint not configured")
        }

        guard let url = config.url(for: endpoint) else {
            throw AuthError.invalidURL
        }

        let request = VerifyEmailRequest(token: token)
        let body = try JSONEncoder().encode(request)

        let response: VerifyEmailResponse = try await networkClient.request(
            url: url,
            method: .POST,
            headers: config.headers(),
            body: body
        )

        return response
    }

    public func resendVerificationEmail(email: String) async throws -> ResendVerificationResponse {
        guard let endpoint = config.endpoints.resendVerification else {
            throw AuthError.configurationError("Resend verification endpoint not configured")
        }

        guard let url = config.url(for: endpoint) else {
            throw AuthError.invalidURL
        }

        let request = ResendVerificationRequest(email: email)
        let body = try JSONEncoder().encode(request)

        let response: ResendVerificationResponse = try await networkClient.request(
            url: url,
            method: .POST,
            headers: config.headers(),
            body: body
        )

        return response
    }

    // MARK: - Password Management

    public func forgotPassword(email: String) async throws -> ForgotPasswordResponse {
        guard let endpoint = config.endpoints.forgotPassword else {
            throw AuthError.configurationError("Forgot password endpoint not configured")
        }

        guard let url = config.url(for: endpoint) else {
            throw AuthError.invalidURL
        }

        let request = ForgotPasswordRequest(email: email)
        let body = try JSONEncoder().encode(request)

        let response: ForgotPasswordResponse = try await networkClient.request(
            url: url,
            method: .POST,
            headers: config.headers(),
            body: body
        )

        return response
    }

    public func resetPassword(token: String, newPassword: String) async throws -> ResetPasswordResponse {
        guard let endpoint = config.endpoints.resetPassword else {
            throw AuthError.configurationError("Reset password endpoint not configured")
        }

        guard let url = config.url(for: endpoint) else {
            throw AuthError.invalidURL
        }

        let body = try config.requestBodies.resetPasswordBody(token: token, newPassword: newPassword)

        let response: ResetPasswordResponse = try await networkClient.request(
            url: url,
            method: .POST,
            headers: config.headers(),
            body: body
        )

        return response
    }

    public func changePassword(token: AuthToken, currentPassword: String, newPassword: String) async throws -> ChangePasswordResponse {
        guard let endpoint = config.endpoints.changePassword else {
            throw AuthError.configurationError("Change password endpoint not configured")
        }

        guard let url = config.url(for: endpoint) else {
            throw AuthError.invalidURL
        }

        let body = try config.requestBodies.changePasswordBody(
            currentPassword: currentPassword, newPassword: newPassword)
        let headers = ["Authorization": token.authorizationHeader]

        let response: ChangePasswordResponse = try await networkClient.request(
            url: url,
            method: .POST,
            headers: config.headers(headers),
            body: body
        )

        return response
    }
}

public struct UserProfile: Codable, Equatable {
    public let id: Int
    public let username: String
    public let email: String
    public let isAdmin: Bool
    public let createdAt: String?
    
    private enum CodingKeys: String, CodingKey {
        case id, username, email
        case isAdmin = "is_admin"
        case createdAt = "created_at"
    }
}

// MARK: - Flexible Response Parsing Helpers

extension AuthClient {
    /// Requests a login or registration token and reads it through the
    /// configured login mapping, or the tolerant default when none is set.
    private func requestToken(url: URL, body: Data) async throws -> AuthToken {
        let jsonObject = try await requestJSONObject(url: url, method: .POST, body: body)
        let mapping = config.responseMapping?.login ?? .tolerant
        guard let token = ResponseParser.parseAuthToken(from: jsonObject, using: mapping) else {
            throw AuthError.decodingError(MappedResponseError.tokenNotFound)
        }
        return token
    }

    /// Fetches a response of unknown shape through the injected network client.
    ///
    /// Token responses are read through key paths, so they decode into a
    /// `JSONValue` first. Keeping that on the injected client preserves its HTTP
    /// status mapping and transport.
    private func requestJSONObject(url: URL, method: HTTPMethod, body: Data?) async throws -> [String: Any] {
        let json: JSONValue = try await networkClient.request(
            url: url,
            method: method,
            headers: config.headers(),
            body: body
        )
        guard let object = json.foundationObject else {
            throw AuthError.decodingError(MappedResponseError.notAnObject)
        }
        return object
    }
}

/// Why a response read through a configured mapping could not be used.
private enum MappedResponseError: Error, LocalizedError {
    case notAnObject
    case tokenNotFound
    case profileNotFound
    case validFieldMissing

    var errorDescription: String? {
        switch self {
        case .notAnObject:
            return "The response is not a JSON object"
        case .tokenNotFound:
            return "The response does not contain an access token at any configured path"
        case .profileNotFound:
            return "The response does not contain a user profile at the configured paths"
        case .validFieldMissing:
            return "The validation response does not contain a boolean \"valid\" field"
        }
    }
}

private struct UserListResponse: Codable {
    let users: [UserProfile]
}


private struct EmptyResponse: Codable {}

/// The body of a token validation response. Servers that answer with an empty
/// object, or omit `valid`, are treated as confirming the token.
private struct ValidationResponse: Codable {
    let valid: Bool?
}

