import XCTest
@testable import AuthKit
import AuthKitTesting

final class AuthClientTransportTests: XCTestCase {
    private let credentials = AuthCredentials(username: "user", password: "pass")

    private func makeMappedClient(_ network: RecordingNetworkClient) throws -> AuthClient {
        let config = try AuthConfig(
            baseURL: XCTUnwrap(URL(string: "https://auth.example.invalid")),
            responseMapping: ResponseMappingConfiguration(
                login: LoginResponseMapping(
                    tokenPath: "data.token",
                    refreshTokenPath: "data.refresh_token",
                    expiresInPath: "data.expires_in",
                    userIdPath: "data.user.id"
                ),
                tokenRefresh: TokenRefreshMapping(tokenPath: "data.token", refreshTokenPath: "data.refresh_token")
            )
        )
        return AuthClient(config: config, networkClient: network)
    }

    private func makeStandardClient(_ network: RecordingNetworkClient) throws -> AuthClient {
        try AuthClient(baseURL: XCTUnwrap(URL(string: "https://auth.example.invalid")), networkClient: network)
    }

    // MARK: Mapped responses use the injected client

    func testMappedLoginUsesInjectedNetworkClient() async throws {
        let network = RecordingNetworkClient()
        network.enqueue(json: #"{"data":{"token":"mapped","refresh_token":"r","expires_in":900,"user":{"id":42}}}"#)
        let client = try makeMappedClient(network)

        let token = try await client.login(credentials: credentials)

        XCTAssertEqual(token.accessToken, "mapped")
        XCTAssertEqual(token.refreshToken, "r")
        XCTAssertEqual(token.expiresIn, 900)
        XCTAssertEqual(token.userId, "42")
        XCTAssertEqual(network.requests.count, 1)
        XCTAssertEqual(network.requests.first?.url.path, "/auth/login")
        XCTAssertEqual(network.requests.first?.method, .POST)
        XCTAssertEqual(network.requests.first?.jsonBody?["username"] as? String, "user")
    }

    func testMappedLoginSurfacesStatusErrorsFromTheClient() async throws {
        let network = RecordingNetworkClient()
        network.enqueue(failure: .unauthorized)
        let client = try makeMappedClient(network)

        do {
            _ = try await client.login(credentials: credentials)
            XCTFail("Expected unauthorized")
        } catch AuthError.unauthorized {
            // Expected: a 401 is no longer reported as a decoding failure.
        }
    }

    func testMappedRegisterAndRefreshUseInjectedNetworkClient() async throws {
        let network = RecordingNetworkClient()
        network.enqueue(json: #"{"data":{"token":"registered"}}"#)
        network.enqueue(json: #"{"data":{"token":"refreshed"}}"#)
        let client = try makeMappedClient(network)

        let registered = try await client.register(
            registration: AuthRegistration(username: "u", email: "u@example.com", password: "p"))
        let refreshed = try await client.refreshToken(
            AuthToken(accessToken: "old", refreshToken: "keep", userId: "7"))

        XCTAssertEqual(registered.accessToken, "registered")
        XCTAssertEqual(refreshed.accessToken, "refreshed")
        XCTAssertEqual(refreshed.refreshToken, "keep")
        XCTAssertEqual(refreshed.userId, "7")
        XCTAssertEqual(network.requests.map(\.url.path), ["/auth/register", "/auth/refresh"])
    }

    func testMappedLoginRejectsMissingTokenAndNonObjectBodies() async throws {
        let network = RecordingNetworkClient()
        network.enqueue(json: #"{"data":{}}"#)
        network.enqueue(json: "[1,2,3]")
        let client = try makeMappedClient(network)

        for _ in 0..<2 {
            do {
                _ = try await client.login(credentials: credentials)
                XCTFail("Expected decodingError")
            } catch AuthError.decodingError {
                // Expected.
            }
        }
    }

    // MARK: Validation body

    func testValidateTokenHonorsValidField() async throws {
        let network = RecordingNetworkClient()
        network.enqueue(json: #"{"valid":false,"message":"revoked"}"#)
        network.enqueue(json: #"{"valid":true}"#)
        network.enqueue(json: "{}")
        network.enqueue(json: #"{"user_id":"abc"}"#)
        network.enqueue(failure: .unauthorized)
        let client = try makeStandardClient(network)
        let token = AuthToken(accessToken: "checked")

        var results: [Bool] = []
        for _ in 0..<5 {
            results.append(try await client.validateToken(token))
        }

        XCTAssertEqual(results, [false, true, true, true, false])
        XCTAssertEqual(network.requests.first?.headers["Authorization"], "Bearer checked")
    }

    func testRequiresValidFieldRejectsABodyWithoutIt() async throws {
        let network = RecordingNetworkClient()
        network.enqueue(json: #"{"valid":true}"#)
        network.enqueue(json: #"{"valid":false}"#)
        network.enqueue(json: "{}")
        network.enqueue(json: #"{"valid":"yes"}"#)
        network.enqueue(failure: .unauthorized)
        let config = try AuthConfig(
            baseURL: XCTUnwrap(URL(string: "https://auth.example.invalid")),
            tokenValidation: .requiresValidField)
        let client = AuthClient(config: config, networkClient: network)
        let token = AuthToken(accessToken: "checked")

        let confirmed = try await client.validateToken(token)
        let denied = try await client.validateToken(token)
        XCTAssertTrue(confirmed)
        XCTAssertFalse(denied)

        for _ in 0..<2 {
            do {
                _ = try await client.validateToken(token)
                XCTFail("A body without a boolean valid field must not confirm the token")
            } catch AuthError.decodingError {
                // Expected: missing, then wrong type.
            }
        }
        let unauthorized = try await client.validateToken(token)
        XCTAssertFalse(unauthorized)
    }

    func testRefreshWithoutRefreshTokenFailsWhenServerReportsInvalid() async throws {
        let network = RecordingNetworkClient()
        network.enqueue(json: #"{"valid":false}"#)
        let client = try makeStandardClient(network)

        do {
            _ = try await client.refreshToken(AuthToken(accessToken: "no-refresh"))
            XCTFail("Expected noToken")
        } catch AuthError.noToken {
            // Expected.
        }
    }

    // MARK: JSONValue

    func testJSONValueMatchesJSONSerializationCasts() throws {
        let data = Data(#"{"i":3600,"d":1.5,"s":"x","b":true,"n":null,"a":[1,"two"],"o":{"k":"v"}}"#.utf8)
        let object = try XCTUnwrap(JSONDecoder().decode(JSONValue.self, from: data).foundationObject)

        XCTAssertEqual(object["i"] as? Int, 3600)
        XCTAssertEqual(object["i"] as? Double, 3600)
        XCTAssertEqual(object["d"] as? Double, 1.5)
        XCTAssertEqual(object["s"] as? String, "x")
        XCTAssertEqual(object["b"] as? Bool, true)
        XCTAssertTrue(object["n"] is NSNull)
        XCTAssertEqual((object["a"] as? [Any])?.count, 2)
        XCTAssertEqual((object["o"] as? [String: Any])?["k"] as? String, "v")
    }
}
