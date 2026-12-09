import XCTest
@testable import AuthKit
import AuthKitTesting

/// Token, validation and status responses in the shapes real servers send.
final class TokenDecodingTests: XCTestCase {
    private let credentials = AuthCredentials(username: "user@example.com", password: "pass")

    private func makeClient(
        _ network: RecordingNetworkClient,
        mapping: ResponseMappingConfiguration? = nil
    ) throws -> AuthClient {
        let config = try AuthConfig(
            baseURL: XCTUnwrap(URL(string: "https://auth.example.invalid")),
            responseMapping: mapping
        )
        return AuthClient(config: config, networkClient: network)
    }

    // MARK: Login

    func testLoginAcceptsEachAccessTokenSpelling() async throws {
        let network = RecordingNetworkClient()
        network.enqueue(json: #"{"access_token":"snake","refresh_token":"r1","token_type":"MAC","expires_in":900,"scope":"read"}"#)
        network.enqueue(json: #"{"accessToken":"camel","refreshToken":"r2","tokenType":"Bearer","expiresIn":60}"#)
        network.enqueue(json: #"{"token":"legacy","refresh_token":"r3"}"#)
        let client = try makeClient(network)

        let snake = try await client.login(credentials: credentials)
        let camel = try await client.login(credentials: credentials)
        let legacy = try await client.login(credentials: credentials)

        XCTAssertEqual(snake.accessToken, "snake")
        XCTAssertEqual(snake.refreshToken, "r1")
        XCTAssertEqual(snake.tokenType, "MAC")
        XCTAssertEqual(snake.expiresIn, 900)
        XCTAssertEqual(snake.scope, "read")
        XCTAssertEqual(camel.accessToken, "camel")
        XCTAssertEqual(camel.refreshToken, "r2")
        XCTAssertEqual(camel.expiresIn, 60)
        XCTAssertEqual(legacy.accessToken, "legacy")
        XCTAssertEqual(legacy.refreshToken, "r3")
        XCTAssertEqual(legacy.tokenType, "Bearer")
        XCTAssertNil(legacy.expiresIn)
    }

    func testLoginPrefersAccessTokenOverLegacyTokenByDefault() async throws {
        let network = RecordingNetworkClient()
        network.enqueue(json: #"{"token":"legacy","accessToken":"camel","access_token":"snake"}"#)
        let client = try makeClient(network)

        let token = try await client.login(credentials: credentials)

        XCTAssertEqual(token.accessToken, "snake")
    }

    func testLoginReadsUserIdentifierAsStringUUIDOrInteger() async throws {
        let network = RecordingNetworkClient()
        network.enqueue(json: #"{"token":"a","user_id":"0E0F0A3C-6E55-4D6B-9B8A-3F1E5B1E7C11"}"#)
        network.enqueue(json: #"{"token":"b","user_id":42}"#)
        network.enqueue(json: #"{"token":"c","userId":"abc"}"#)
        network.enqueue(json: #"{"token":"d","uid":7}"#)
        network.enqueue(json: #"{"token":"e"}"#)
        let client = try makeClient(network)

        var identifiers: [String?] = []
        for _ in 0..<5 {
            identifiers.append(try await client.login(credentials: credentials).userId)
        }

        XCTAssertEqual(identifiers, ["0E0F0A3C-6E55-4D6B-9B8A-3F1E5B1E7C11", "42", "abc", "7", nil])
    }

    func testLoginAcceptsNumericStringExpiry() async throws {
        let network = RecordingNetworkClient()
        network.enqueue(json: #"{"access_token":"a","expires_in":"3600"}"#)
        network.enqueue(json: #"{"access_token":"b","expires_in":1.5}"#)
        let client = try makeClient(network)

        let text = try await client.login(credentials: credentials)
        let fractional = try await client.login(credentials: credentials)

        XCTAssertEqual(text.expiresIn, 3600)
        XCTAssertEqual(fractional.expiresIn, 1.5)
    }

    func testLoginRejectsMissingOrEmptyToken() async throws {
        let network = RecordingNetworkClient()
        network.enqueue(json: #"{"user_id":1}"#)
        network.enqueue(json: #"{"access_token":""}"#)
        let client = try makeClient(network)

        for _ in 0..<2 {
            do {
                _ = try await client.login(credentials: credentials)
                XCTFail("Expected decodingError")
            } catch AuthError.decodingError {
                // Expected.
            }
        }
    }

    func testRegisterUsesTheSameTolerantDecoding() async throws {
        let network = RecordingNetworkClient()
        network.enqueue(json: #"{"token":"registered","user_id":"u-1","refresh_token":"r"}"#)
        let client = try makeClient(network)

        let token = try await client.register(
            registration: AuthRegistration(username: "n", email: "n@example.com", password: "p"))

        XCTAssertEqual(token.accessToken, "registered")
        XCTAssertEqual(token.userId, "u-1")
        XCTAssertEqual(token.refreshToken, "r")
    }

    // MARK: Configured fallback paths

    func testConfiguredFallbackPathsSetPrecedence() async throws {
        let legacyFirst = ResponseMappingConfiguration(
            login: LoginResponseMapping(tokenPath: "token", tokenFallbackPaths: ["access_token"]),
            tokenRefresh: TokenRefreshMapping(tokenPath: "token", tokenFallbackPaths: ["access_token", "accessToken"])
        )
        let network = RecordingNetworkClient()
        network.enqueue(json: #"{"token":"legacy","access_token":"snake"}"#)
        network.enqueue(json: #"{"access_token":"only-snake"}"#)
        network.enqueue(json: #"{"accessToken":"refreshed-camel"}"#)
        let client = try makeClient(network, mapping: legacyFirst)

        let preferred = try await client.login(credentials: credentials)
        let fallback = try await client.login(credentials: credentials)
        let refreshed = try await client.refreshToken(AuthToken(accessToken: "old", refreshToken: "r"))

        XCTAssertEqual(preferred.accessToken, "legacy")
        XCTAssertEqual(fallback.accessToken, "only-snake")
        XCTAssertEqual(refreshed.accessToken, "refreshed-camel")
    }

    func testExplicitMappingWithoutFallbacksStaysStrict() async throws {
        let strict = ResponseMappingConfiguration(login: LoginResponseMapping(tokenPath: "data.jwt"))
        let network = RecordingNetworkClient()
        network.enqueue(json: #"{"access_token":"not-at-the-configured-path"}"#)
        let client = try makeClient(network, mapping: strict)

        do {
            _ = try await client.login(credentials: credentials)
            XCTFail("Expected decodingError")
        } catch AuthError.decodingError {
            // Expected.
        }
    }

    func testLoginOnlyMappingLeavesRefreshTolerant() async throws {
        let loginOnly = ResponseMappingConfiguration(login: LoginResponseMapping(tokenPath: "data.jwt"))
        let network = RecordingNetworkClient()
        network.enqueue(json: #"{"token":"refreshed"}"#)
        let client = try makeClient(network, mapping: loginOnly)

        let refreshed = try await client.refreshToken(AuthToken(accessToken: "old", refreshToken: "r"))

        XCTAssertEqual(refreshed.accessToken, "refreshed")
    }

    // MARK: Refresh

    func testRefreshKeepsWhatTheServerOmits() async throws {
        let network = RecordingNetworkClient()
        network.enqueue(json: #"{"access_token":"next","expires_in":900}"#)
        let client = try makeClient(network)
        let old = AuthToken(
            accessToken: "old", refreshToken: "keep-refresh", scope: "keep-scope", userId: "keep-user")

        let refreshed = try await client.refreshToken(old)

        XCTAssertEqual(refreshed.accessToken, "next")
        XCTAssertEqual(refreshed.refreshToken, "keep-refresh")
        XCTAssertEqual(refreshed.scope, "keep-scope")
        XCTAssertEqual(refreshed.userId, "keep-user")
        XCTAssertEqual(refreshed.expiresIn, 900)
    }

    func testRefreshTakesRotatedValuesWhenPresent() async throws {
        let network = RecordingNetworkClient()
        network.enqueue(json: #"{"accessToken":"next","refreshToken":"rotated","scope":"narrow"}"#)
        let client = try makeClient(network)
        let old = AuthToken(accessToken: "old", refreshToken: "first", scope: "wide", userId: "u")

        let refreshed = try await client.refreshToken(old)

        XCTAssertEqual(refreshed.refreshToken, "rotated")
        XCTAssertEqual(refreshed.scope, "narrow")
        XCTAssertEqual(refreshed.userId, "u")
    }

    // MARK: ResponseParser

    func testParseUserIdentifierAndLegacyIntegerAccessor() {
        let mapping = LoginResponseMapping(tokenPath: "token", userIdPath: "user.id", userIdFallbackPaths: ["uid"])

        XCTAssertEqual(
            ResponseParser.parseUserIdentifier(from: ["user": ["id": "abc"]], using: mapping), "abc")
        XCTAssertEqual(ResponseParser.parseUserIdentifier(from: ["uid": 9], using: mapping), "9")
        XCTAssertNil(ResponseParser.parseUserIdentifier(from: ["user": ["id": ""]], using: mapping))
        XCTAssertNil(ResponseParser.parseUserIdentifier(from: [:], using: mapping))
        XCTAssertEqual(ResponseParser.parseUserId(from: ["uid": 9], using: mapping), 9)
        XCTAssertNil(ResponseParser.parseUserId(from: ["user": ["id": "abc"]], using: mapping))
    }

    // MARK: Status responses

    func testStatusResponsesTreatMissingSuccessAsSuccess() throws {
        let messageOnly = Data(#"{"message":"done"}"#.utf8)
        let explicitFailure = Data(#"{"success":false,"message":"nope"}"#.utf8)
        let decoder = JSONDecoder()

        XCTAssertEqual(
            try decoder.decode(ForgotPasswordResponse.self, from: messageOnly),
            ForgotPasswordResponse(success: true, message: "done"))
        XCTAssertEqual(
            try decoder.decode(ResetPasswordResponse.self, from: messageOnly),
            ResetPasswordResponse(success: true, message: "done"))
        XCTAssertEqual(
            try decoder.decode(ChangePasswordResponse.self, from: messageOnly),
            ChangePasswordResponse(success: true, message: "done"))
        XCTAssertEqual(
            try decoder.decode(ResendVerificationResponse.self, from: messageOnly),
            ResendVerificationResponse(success: true, message: "done"))
        XCTAssertFalse(try decoder.decode(ForgotPasswordResponse.self, from: explicitFailure).success)
        XCTAssertFalse(try decoder.decode(ResendVerificationResponse.self, from: explicitFailure).success)
    }

    func testVerifyEmailResponseAcceptsEveryUserIdentifierShape() throws {
        let decoder = JSONDecoder()
        let integer = try decoder.decode(
            VerifyEmailResponse.self, from: Data(#"{"success":true,"token":"t","user_id":123}"#.utf8))
        let uuid = try decoder.decode(
            VerifyEmailResponse.self, from: Data(#"{"message":"ok","user_id":"A-UUID"}"#.utf8))
        let camel = try decoder.decode(VerifyEmailResponse.self, from: Data(#"{"userId":"camel"}"#.utf8))
        let none = try decoder.decode(VerifyEmailResponse.self, from: Data("{}".utf8))

        XCTAssertEqual(integer.userId, 123)
        XCTAssertEqual(integer.userIdentifier, "123")
        XCTAssertNil(uuid.userId)
        XCTAssertEqual(uuid.userIdentifier, "A-UUID")
        XCTAssertTrue(uuid.success)
        XCTAssertEqual(camel.userIdentifier, "camel")
        XCTAssertNil(none.userIdentifier)
        XCTAssertTrue(none.success)

        XCTAssertEqual(VerifyEmailResponse(success: true, userId: 5).userIdentifier, "5")
        let roundTrip = try decoder.decode(VerifyEmailResponse.self, from: JSONEncoder().encode(uuid))
        XCTAssertEqual(roundTrip, uuid)
    }

    func testVerifyEmailAutoLoginKeepsNonIntegerUserIdentifier() async throws {
        let client = VerifyingClient(response: VerifyEmailResponse(
            success: true, token: "auto-login", userIdentifier: "0E0F0A3C-6E55-4D6B-9B8A-3F1E5B1E7C11"))
        let storage = InMemoryTokenStorage()
        let manager = AuthManager(client: client, storage: storage, logger: SilentAuthLogger())

        try await manager.verifyEmail(token: "email-token")

        let stored = await storage.token
        XCTAssertEqual(stored?.accessToken, "auto-login")
        XCTAssertEqual(stored?.userId, "0E0F0A3C-6E55-4D6B-9B8A-3F1E5B1E7C11")
    }
}

private struct VerifyingClient: AuthClientProtocol {
    let response: VerifyEmailResponse

    func login(credentials: AuthCredentials) async throws -> AuthToken { ScriptedAuthClient.defaultToken }
    func register(registration: AuthRegistration) async throws -> AuthToken { ScriptedAuthClient.defaultToken }
    func refreshToken(_ token: AuthToken) async throws -> AuthToken { token }
    func logout(token: AuthToken) async throws {}
    func validateToken(_ token: AuthToken) async throws -> Bool { true }
    func verifyEmail(token: String) async throws -> VerifyEmailResponse { response }
}
