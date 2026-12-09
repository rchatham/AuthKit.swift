#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif
import Foundation
import XCTest
@testable import AuthKit
import AuthKitTesting

@MainActor
final class AuthManagerLoggingTests: XCTestCase {
    func testLoginLogsExcludeTokensAndRawErrorDescriptions() async throws {
        let accessTokenMarker = "access-token-marker"
        let credentialMarker = "credential-marker"
        let logger = RecordingAuthLogger()

        let successfulManager = AuthManager(
            client: LoginAuthClient(result: .success(AuthToken(accessToken: accessTokenMarker))),
            storage: InMemoryTokenStorage(),
            logger: logger
        )
        try await successfulManager.login(
            credentials: AuthCredentials(username: "user@example.com", password: "password-marker")
        )

        let failingManager = AuthManager(
            client: LoginAuthClient(
                result: .failure(CredentialBearingError(credential: credentialMarker))
            ),
            storage: InMemoryTokenStorage(),
            logger: logger
        )
        do {
            try await failingManager.login(
                credentials: AuthCredentials(username: "user@example.com", password: "password-marker")
            )
            XCTFail("Expected login to fail")
        } catch is CredentialBearingError {
            // Expected.
        }

        let output = logger.transcript
        XCTAssertTrue(output.contains("CredentialBearingError"))
        XCTAssertFalse(output.contains(accessTokenMarker))
        XCTAssertFalse(output.contains(credentialMarker))
        XCTAssertFalse(output.contains("password-marker"))
        XCTAssertFalse(output.contains("user@example.com"))
        XCTAssertFalse(output.contains("Authentication failed"))
        XCTAssertTrue(logger.entries.contains { $0.level == .error && $0.category == "manager" })
    }

    func testManagerWritesNothingToStandardOutput() async throws {
        let output = try await captureStandardOutput {
            let manager = AuthManager(
                client: LoginAuthClient(result: .success(AuthToken(accessToken: "stdout-marker"))),
                storage: InMemoryTokenStorage(),
                logger: SilentAuthLogger()
            )
            try await manager.login(credentials: AuthCredentials(username: "u", password: "p"))
        }

        XCTAssertEqual(output, "")
    }

    func testModelDescriptionsAreRedacted() {
        let token = AuthToken(accessToken: "access-marker", refreshToken: "refresh-marker", userId: "user-marker")
        let credentials = AuthCredentials(username: "name-marker", password: "password-marker")
        let registration = AuthRegistration(
            username: "name-marker", email: "email-marker@example.com", password: "password-marker")
        let state = AuthState.authenticated(token)

        let text = [
            "\(token)", String(reflecting: token),
            "\(credentials)", String(reflecting: credentials),
            "\(registration)", String(reflecting: registration),
            "\(state)", String(reflecting: state),
            "\(Optional(token) as Any)", "\([token])",
        ].joined(separator: "\n")

        for marker in ["access-marker", "refresh-marker", "user-marker", "name-marker", "password-marker", "email-marker"] {
            XCTAssertFalse(text.contains(marker), "\(marker) leaked into a description")
        }
        XCTAssertEqual("\(AuthState.unauthenticated)", "unauthenticated")
        XCTAssertEqual("\(AuthState.loading)", "loading")
    }

    private func captureStandardOutput(
        during operation: () async throws -> Void
    ) async throws -> String {
        fflush(stdout)
        let originalStandardOutput = dup(STDOUT_FILENO)
        guard originalStandardOutput >= 0 else {
            throw StandardOutputCaptureError.couldNotDuplicateOutput
        }

        let pipe = Pipe()
        guard dup2(pipe.fileHandleForWriting.fileDescriptor, STDOUT_FILENO) >= 0 else {
            close(originalStandardOutput)
            throw StandardOutputCaptureError.couldNotRedirectOutput
        }

        do {
            try await operation()
        } catch {
            fflush(stdout)
            dup2(originalStandardOutput, STDOUT_FILENO)
            close(originalStandardOutput)
            pipe.fileHandleForWriting.closeFile()
            throw error
        }

        fflush(stdout)
        guard dup2(originalStandardOutput, STDOUT_FILENO) >= 0 else {
            close(originalStandardOutput)
            pipe.fileHandleForWriting.closeFile()
            throw StandardOutputCaptureError.couldNotRestoreOutput
        }
        close(originalStandardOutput)
        pipe.fileHandleForWriting.closeFile()

        return String(
            decoding: pipe.fileHandleForReading.readDataToEndOfFile(),
            as: UTF8.self
        )
    }
}

private enum StandardOutputCaptureError: Error {
    case couldNotDuplicateOutput
    case couldNotRedirectOutput
    case couldNotRestoreOutput
}

private struct CredentialBearingError: LocalizedError, CustomStringConvertible {
    let credential: String

    var errorDescription: String? {
        description
    }

    var description: String {
        "Authentication failed with credential: \(credential)"
    }
}


private final class LoginAuthClient: AuthClientProtocol {
    let result: Result<AuthToken, Error>

    init(result: Result<AuthToken, Error>) {
        self.result = result
    }

    func login(credentials: AuthCredentials) async throws -> AuthToken {
        try result.get()
    }

    func register(registration: AuthRegistration) async throws -> AuthToken {
        fatalError("Unused in logging test")
    }

    func refreshToken(_ token: AuthToken) async throws -> AuthToken {
        fatalError("Unused in logging test")
    }

    func logout(token: AuthToken) async throws {
        fatalError("Unused in logging test")
    }

    func validateToken(_ token: AuthToken) async throws -> Bool {
        fatalError("Unused in logging test")
    }

    func getProfile(token: AuthToken) async throws -> UserProfile {
        fatalError("Unused in logging test")
    }

    func listUsers(token: AuthToken) async throws -> [UserProfile] {
        fatalError("Unused in logging test")
    }

    func verifyEmail(token: String) async throws -> VerifyEmailResponse {
        fatalError("Unused in logging test")
    }

    func resendVerificationEmail(email: String) async throws -> ResendVerificationResponse {
        fatalError("Unused in logging test")
    }

    func forgotPassword(email: String) async throws -> ForgotPasswordResponse {
        fatalError("Unused in logging test")
    }

    func resetPassword(token: String, newPassword: String) async throws -> ResetPasswordResponse {
        fatalError("Unused in logging test")
    }

    func changePassword(
        token: AuthToken,
        currentPassword: String,
        newPassword: String
    ) async throws -> ChangePasswordResponse {
        fatalError("Unused in logging test")
    }
}
