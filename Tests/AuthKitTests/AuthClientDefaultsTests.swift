import XCTest
@testable import AuthKit
import AuthKitTesting

/// A client that implements only the five required operations.
private struct MinimalAuthClient: AuthClientProtocol {
    func login(credentials: AuthCredentials) async throws -> AuthToken { ScriptedAuthClient.defaultToken }
    func register(registration: AuthRegistration) async throws -> AuthToken { ScriptedAuthClient.defaultToken }
    func refreshToken(_ token: AuthToken) async throws -> AuthToken { token }
    func logout(token: AuthToken) async throws {}
    func validateToken(_ token: AuthToken) async throws -> Bool { true }
}

final class AuthClientDefaultsTests: XCTestCase {
    private let token = AuthToken(accessToken: "defaults-access")

    private func assertConfigurationError(
        _ expected: String,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ operation: () async throws -> Void
    ) async {
        do {
            try await operation()
            XCTFail("Expected configurationError", file: file, line: line)
        } catch AuthError.configurationError(let message) {
            XCTAssertEqual(message, expected, file: file, line: line)
        } catch {
            XCTFail("Expected configurationError, got \(error)", file: file, line: line)
        }
    }

    func testOptionalOperationsDefaultToUnsupportedNamingOperationAndType() async {
        let client = MinimalAuthClient()
        let token = token

        await assertConfigurationError("getProfile is not supported by MinimalAuthClient") {
            _ = try await client.getProfile(token: token)
        }
        await assertConfigurationError("listUsers is not supported by MinimalAuthClient") {
            _ = try await client.listUsers(token: token)
        }
        await assertConfigurationError("verifyEmail is not supported by MinimalAuthClient") {
            _ = try await client.verifyEmail(token: "t")
        }
        await assertConfigurationError("resendVerificationEmail is not supported by MinimalAuthClient") {
            _ = try await client.resendVerificationEmail(email: "a@example.com")
        }
        await assertConfigurationError("forgotPassword is not supported by MinimalAuthClient") {
            _ = try await client.forgotPassword(email: "a@example.com")
        }
        await assertConfigurationError("resetPassword is not supported by MinimalAuthClient") {
            _ = try await client.resetPassword(token: "t", newPassword: "p")
        }
        await assertConfigurationError("changePassword is not supported by MinimalAuthClient") {
            _ = try await client.changePassword(token: token, currentPassword: "a", newPassword: "b")
        }
    }

    func testDefaultsApplyThroughAnExistential() async {
        let client: any AuthClientProtocol = MinimalAuthClient()
        let token = token
        await assertConfigurationError("getProfile is not supported by MinimalAuthClient") {
            _ = try await client.getProfile(token: token)
        }
    }

    func testUnavailableClientThrowsReasonForEverythingButLogout() async throws {
        let client = UnavailableAuthClient(reason: "Backend is not configured")
        let token = token
        let reason = "Backend is not configured"

        await assertConfigurationError(reason) {
            _ = try await client.login(credentials: AuthCredentials(username: "u", password: "p"))
        }
        await assertConfigurationError(reason) {
            _ = try await client.register(
                registration: AuthRegistration(username: "u", email: "u@example.com", password: "p"))
        }
        await assertConfigurationError(reason) { _ = try await client.refreshToken(token) }
        await assertConfigurationError(reason) { _ = try await client.validateToken(token) }
        await assertConfigurationError(reason) { _ = try await client.getProfile(token: token) }
        await assertConfigurationError(reason) { _ = try await client.listUsers(token: token) }
        await assertConfigurationError(reason) { _ = try await client.verifyEmail(token: "t") }
        await assertConfigurationError(reason) { _ = try await client.resendVerificationEmail(email: "e") }
        await assertConfigurationError(reason) { _ = try await client.forgotPassword(email: "e") }
        await assertConfigurationError(reason) { _ = try await client.resetPassword(token: "t", newPassword: "p") }
        await assertConfigurationError(reason) {
            _ = try await client.changePassword(token: token, currentPassword: "a", newPassword: "b")
        }

        try await client.logout(token: token)
    }

    func testUnavailableClientStillLetsManagerSignOutLocally() async throws {
        let storage = InMemoryTokenStorage(token: token)
        let manager = AuthManager(
            client: UnavailableAuthClient(reason: "offline"), storage: storage, logger: SilentAuthLogger())
        await manager.waitForInitialTokenLoad()
        let loaded = await MainActor.run { manager.isAuthenticated }
        XCTAssertTrue(loaded)

        try await manager.logout()

        let authenticated = await MainActor.run { manager.isAuthenticated }
        XCTAssertFalse(authenticated)
        let stored = await storage.token
        XCTAssertNil(stored)
    }
}

final class AuthKitTestingTests: XCTestCase {
    func testScriptedClientRecordsCallsAndUsesDefaults() async throws {
        let client = ScriptedAuthClient()
        let credentials = AuthCredentials(username: "user", password: "pass")

        let token = try await client.login(credentials: credentials)
        let refreshed = try await client.refreshToken(token)
        let valid = try await client.validateToken(token)
        try await client.logout(token: token)

        XCTAssertEqual(token, ScriptedAuthClient.defaultToken)
        XCTAssertEqual(refreshed, token)
        XCTAssertTrue(valid)
        let logins = await client.loginCalls.map(\.username)
        let refreshes = await client.refreshCalls
        let logouts = await client.logoutCalls
        XCTAssertEqual(logins, ["user"])
        XCTAssertEqual(refreshes, [token])
        XCTAssertEqual(logouts, [token])
    }

    func testScriptedClientRunsHandlersAndRecordsBeforeFailing() async {
        let client = ScriptedAuthClient(refresh: { _ in throw AuthError.unauthorized })
        do {
            _ = try await client.refreshToken(ScriptedAuthClient.defaultToken)
            XCTFail("Expected scripted refresh failure")
        } catch AuthError.unauthorized {
            // Expected.
        } catch {
            XCTFail("Unexpected error \(error)")
        }
        let count = await client.refreshCalls.count
        XCTAssertEqual(count, 1)

        await client.setRefresh { old in AuthToken(accessToken: "next", refreshToken: old.refreshToken) }
        let next = try? await client.refreshToken(ScriptedAuthClient.defaultToken)
        XCTAssertEqual(next?.accessToken, "next")
    }

    func testRecordingNetworkClientReplaysQueueAndRecordsRequests() async throws {
        struct Reply: Codable, Equatable { let value: Int }
        let network = RecordingNetworkClient()
        network.enqueue(json: #"{"value":7}"#)
        network.enqueue(failure: .unauthorized)
        let url = try XCTUnwrap(URL(string: "https://example.invalid/a"))

        let reply: Reply = try await network.request(
            url: url, method: .POST, headers: ["X-Test": "1"], body: Data(#"{"k":"v"}"#.utf8))
        XCTAssertEqual(reply, Reply(value: 7))

        do {
            let _: Reply = try await network.request(url: url, method: .GET, headers: nil, body: nil)
            XCTFail("Expected queued failure")
        } catch AuthError.unauthorized {
            // Expected.
        }
        do {
            let _: Reply = try await network.request(url: url, method: .GET, headers: nil, body: nil)
            XCTFail("Expected empty-queue failure")
        } catch AuthError.invalidResponse {
            // Expected.
        }

        let requests = network.requests
        XCTAssertEqual(requests.count, 3)
        XCTAssertEqual(requests[0].method, .POST)
        XCTAssertEqual(requests[0].headers, ["X-Test": "1"])
        XCTAssertEqual(requests[0].jsonBody?["k"] as? String, "v")
        XCTAssertNil(requests[1].body)
    }
}
