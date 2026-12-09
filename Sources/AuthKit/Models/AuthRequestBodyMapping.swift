import Foundation

/// The JSON bodies `AuthClient` sends for registration, refresh and password requests.
///
/// Servers disagree on field names. The default, ``authKit``, keeps the bodies
/// AuthKit has always sent; ``vaporServer`` matches AuthKit's own Vapor server.
public struct AuthRequestBodyMapping: Equatable, Sendable {
    /// The shape of a registration body.
    public enum Registration: Equatable, Sendable {
        /// `{username, email, password, firstName, lastName}`.
        case authKit
        /// `{email, password, name}`, with the name taken from `name`.
        case emailPasswordName(name: NameSource)
    }

    /// Where the `name` of an `{email, password, name}` registration comes from.
    public enum NameSource: Equatable, Sendable {
        /// The registration's `username`. The first and last name are never sent.
        case username
        /// The first and last name joined by a space when either is set, and the username otherwise.
        case fullName
    }

    /// The registration body shape.
    public var registration: Registration
    /// The key that carries the refresh token in a refresh request.
    public var refreshTokenKey: String
    /// The key that carries the new password in a reset-password request.
    public var resetPasswordNewPasswordKey: String
    /// The key that carries the current password in a change-password request.
    public var changePasswordCurrentPasswordKey: String
    /// The key that carries the new password in a change-password request.
    public var changePasswordNewPasswordKey: String

    public init(
        registration: Registration = .authKit,
        refreshTokenKey: String = "refresh_token",
        resetPasswordNewPasswordKey: String = "new_password",
        changePasswordCurrentPasswordKey: String = "current_password",
        changePasswordNewPasswordKey: String = "new_password"
    ) {
        self.registration = registration
        self.refreshTokenKey = refreshTokenKey
        self.resetPasswordNewPasswordKey = resetPasswordNewPasswordKey
        self.changePasswordCurrentPasswordKey = changePasswordCurrentPasswordKey
        self.changePasswordNewPasswordKey = changePasswordNewPasswordKey
    }

    /// The bodies AuthKit has always sent: snake-case keys and the full registration shape.
    public static let authKit = AuthRequestBodyMapping()

    /// The bodies AuthKit's own Vapor server (`Server/`) decodes.
    ///
    /// Registration sends the `username` as the server's `name`. Use
    /// `.emailPasswordName(name: .fullName)` to send the first and last name instead.
    public static let vaporServer = AuthRequestBodyMapping(
        registration: .emailPasswordName(name: .username),
        refreshTokenKey: "refreshToken",
        resetPasswordNewPasswordKey: "password",
        changePasswordCurrentPasswordKey: "currentPassword",
        changePasswordNewPasswordKey: "newPassword"
    )

    // MARK: - Body encoding

    func registrationBody(_ registration: AuthRegistration) throws -> Data {
        switch self.registration {
        case .authKit:
            return try JSONEncoder().encode(registration)
        case .emailPasswordName(let source):
            let name: String
            switch source {
            case .username:
                name = registration.username
            case .fullName:
                let fullName = [registration.firstName, registration.lastName]
                    .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                    .joined(separator: " ")
                name = fullName.isEmpty ? registration.username : fullName
            }
            return try JSONEncoder().encode([
                "email": registration.email,
                "password": registration.password,
                "name": name,
            ])
        }
    }

    func refreshBody(refreshToken: String) throws -> Data {
        try JSONEncoder().encode([refreshTokenKey: refreshToken])
    }

    func resetPasswordBody(token: String, newPassword: String) throws -> Data {
        try JSONEncoder().encode(["token": token, resetPasswordNewPasswordKey: newPassword])
    }

    func changePasswordBody(currentPassword: String, newPassword: String) throws -> Data {
        guard changePasswordCurrentPasswordKey != changePasswordNewPasswordKey else {
            throw AuthError.configurationError(
                "Change-password request keys must differ - both are \(changePasswordNewPasswordKey)")
        }
        return try JSONEncoder().encode([
            changePasswordCurrentPasswordKey: currentPassword,
            changePasswordNewPasswordKey: newPassword,
        ])
    }
}
