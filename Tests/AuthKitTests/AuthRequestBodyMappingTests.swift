import XCTest
@testable import AuthKit
import AuthKitTesting

final class AuthRequestBodyMappingTests: XCTestCase {
    private func makeClient(
        _ network: RecordingNetworkClient,
        bodies: AuthRequestBodyMapping,
        endpoints: AuthEndpoints = .default
    ) throws -> AuthClient {
        let config = try AuthConfig(
            baseURL: XCTUnwrap(URL(string: "https://auth.example.invalid")),
            endpoints: endpoints,
            requestBodies: bodies
        )
        return AuthClient(config: config, networkClient: network)
    }

    private func keys(_ request: RecordingNetworkClient.Request?) -> Set<String> {
        Set(request?.jsonBody?.keys.map { $0 } ?? [])
    }

    func testDefaultBodiesAreUnchanged() async throws {
        let network = RecordingNetworkClient()
        network.enqueue(json: #"{"access_token":"a"}"#)
        network.enqueue(json: #"{"access_token":"b"}"#)
        network.enqueue(json: "{}")
        network.enqueue(json: "{}")
        let client = try makeClient(network, bodies: .authKit)

        _ = try await client.register(registration: AuthRegistration(
            username: "user", email: "u@example.com", password: "pw", firstName: "Ada", lastName: "Lovelace"))
        _ = try await client.refreshToken(AuthToken(accessToken: "old", refreshToken: "refresh-value"))
        _ = try await client.resetPassword(token: "reset-token", newPassword: "new-pw")
        _ = try await client.changePassword(
            token: AuthToken(accessToken: "a"), currentPassword: "old-pw", newPassword: "new-pw")

        let requests = network.requests
        XCTAssertEqual(keys(requests[0]), ["username", "email", "password", "firstName", "lastName"])
        XCTAssertEqual(requests[1].jsonBody?["refresh_token"] as? String, "refresh-value")
        XCTAssertEqual(keys(requests[1]), ["refresh_token"])
        XCTAssertEqual(requests[2].jsonBody?["new_password"] as? String, "new-pw")
        XCTAssertEqual(requests[2].jsonBody?["token"] as? String, "reset-token")
        XCTAssertEqual(requests[3].jsonBody?["current_password"] as? String, "old-pw")
        XCTAssertEqual(requests[3].jsonBody?["new_password"] as? String, "new-pw")
        XCTAssertEqual(requests[3].headers["Authorization"], "Bearer a")
    }

    func testVaporServerBodiesAndRoutesMatchTheServerContract() async throws {
        let network = RecordingNetworkClient()
        network.enqueue(json: #"{"token":"a","user_id":"u","refresh_token":"r"}"#)
        network.enqueue(json: #"{"access_token":"b","token_type":"Bearer","expires_in":900}"#)
        network.enqueue(json: #"{"message":"reset"}"#)
        network.enqueue(json: #"{"message":"changed"}"#)
        network.enqueue(json: #"{"message":"bye"}"#)
        network.enqueue(json: #"{"valid":true,"user_id":"u"}"#)
        let client = try makeClient(network, bodies: .vaporServer, endpoints: .vaporServer)
        let token = AuthToken(accessToken: "a", refreshToken: "refresh-value")

        _ = try await client.register(
            registration: AuthRegistration(username: "Display Name", email: "u@example.com", password: "pw"))
        _ = try await client.refreshToken(token)
        let reset = try await client.resetPassword(token: "reset-token", newPassword: "new-pw")
        let changed = try await client.changePassword(token: token, currentPassword: "old-pw", newPassword: "new-pw")
        try await client.logout(token: token)
        let valid = try await client.validateToken(token)

        let requests = network.requests
        XCTAssertEqual(
            requests.map(\.url.path),
            ["/auth/register", "/auth/refresh", "/auth/reset-password", "/change-password", "/logout", "/verify"])
        XCTAssertEqual(keys(requests[0]), ["email", "password", "name"])
        XCTAssertEqual(requests[0].jsonBody?["name"] as? String, "Display Name")
        XCTAssertEqual(requests[1].jsonBody?["refreshToken"] as? String, "refresh-value")
        XCTAssertEqual(keys(requests[1]), ["refreshToken"])
        XCTAssertEqual(requests[2].jsonBody?["password"] as? String, "new-pw")
        XCTAssertEqual(keys(requests[2]), ["token", "password"])
        XCTAssertEqual(requests[3].jsonBody?["currentPassword"] as? String, "old-pw")
        XCTAssertEqual(requests[3].jsonBody?["newPassword"] as? String, "new-pw")
        XCTAssertTrue(reset.success)
        XCTAssertEqual(changed.message, "changed")
        XCTAssertTrue(valid)
    }

    func testEmailPasswordNameSources() throws {
        func name(_ source: AuthRequestBodyMapping.NameSource, _ registration: AuthRegistration) throws -> String? {
            let mapping = AuthRequestBodyMapping(registration: .emailPasswordName(name: source))
            let body = try mapping.registrationBody(registration)
            let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: body) as? [String: String])
            XCTAssertEqual(Set(object.keys), ["email", "password", "name"])
            return object["name"]
        }
        let full = AuthRegistration(
            username: "handle", email: "e", password: "p", firstName: "Ada", lastName: "Lovelace")
        let firstOnly = AuthRegistration(username: "handle", email: "e", password: "p", firstName: " Ada ")
        let blank = AuthRegistration(username: "handle", email: "e", password: "p", firstName: " ", lastName: "")

        // .username never sends the first or last name.
        XCTAssertEqual(try name(.username, full), "handle")
        XCTAssertEqual(try name(.username, blank), "handle")
        // .fullName prefers them and falls back to the username.
        XCTAssertEqual(try name(.fullName, full), "Ada Lovelace")
        XCTAssertEqual(try name(.fullName, firstOnly), "Ada")
        XCTAssertEqual(try name(.fullName, blank), "handle")
        XCTAssertEqual(AuthRequestBodyMapping.vaporServer.registration, .emailPasswordName(name: .username))
    }

    func testChangePasswordRejectsCollidingKeys() {
        let mapping = AuthRequestBodyMapping(
            changePasswordCurrentPasswordKey: "password", changePasswordNewPasswordKey: "password")

        XCTAssertThrowsError(try mapping.changePasswordBody(currentPassword: "a", newPassword: "b")) { error in
            guard case AuthError.configurationError = error else {
                return XCTFail("Expected configurationError, got \(error)")
            }
        }
    }
}
