import XCTest
@testable import AuthKit
import AuthKitTesting

final class UserProfileDecodingTests: XCTestCase {
    private func decode(_ json: String) throws -> AuthUserProfile {
        try JSONDecoder().decode(AuthUserProfile.self, from: Data(json.utf8))
    }

    func testDecodesVaporServerProfile() throws {
        let profile = try decode(#"""
        {"id":"0E0F0A3C-6E55-4D6B-9B8A-3F1E5B1E7C11","email":"ada@example.com","name":"Ada Lovelace",
         "isAdmin":true,"isEmailVerified":true,"createdAt":"2026-01-02T03:04:05Z"}
        """#)

        XCTAssertEqual(profile.id?.uuidValue, UUID(uuidString: "0E0F0A3C-6E55-4D6B-9B8A-3F1E5B1E7C11"))
        XCTAssertEqual(profile.email, "ada@example.com")
        XCTAssertEqual(profile.name, "Ada Lovelace")
        XCTAssertNil(profile.username)
        XCTAssertEqual(profile.displayName, "Ada Lovelace")
        XCTAssertTrue(profile.isAdmin)
        XCTAssertTrue(profile.isEmailVerified)
        XCTAssertEqual(profile.createdAt, Date(timeIntervalSince1970: 1_767_323_045))
    }

    func testDecodesLegacySnakeCaseProfileWithIntegerID() throws {
        let profile = try decode(#"""
        {"id":42,"username":"ada","email":"ada@example.com","is_admin":true,
         "is_email_verified":true,"created_at":"2026-01-02T03:04:05.250Z"}
        """#)

        XCTAssertEqual(profile.id, .integer(42))
        XCTAssertNil(profile.id?.uuidValue)
        XCTAssertEqual(profile.id?.stringValue, "42")
        XCTAssertEqual(profile.username, "ada")
        XCTAssertEqual(profile.displayName, "ada")
        XCTAssertTrue(profile.isAdmin)
        XCTAssertTrue(profile.isEmailVerified)
        XCTAssertEqual(
            try XCTUnwrap(profile.createdAt).timeIntervalSince1970, 1_767_323_045.25, accuracy: 0.001)
    }

    func testIdentifierShapesAndAlternateKeys() throws {
        XCTAssertEqual(try decode(#"{"id":"opaque-id","email":"e"}"#).id, .string("opaque-id"))
        XCTAssertEqual(try decode(#"{"user_id":7,"email":"e"}"#).id, .integer(7))
        XCTAssertEqual(try decode(#"{"userId":"x","email":"e"}"#).id, .string("x"))
        XCTAssertNil(try decode(#"{"email":"e"}"#).id)
        XCTAssertNil(try decode(#"{"id":null,"email":"e"}"#).id)
        XCTAssertNil(try decode(#"{"id":"","email":"e"}"#).id)
    }

    func testMissingFlagsDefaultToFalseAndDatesAreOptional() throws {
        let profile = try decode(#"{"email":"e","created_at":null}"#)

        XCTAssertFalse(profile.isAdmin)
        XCTAssertFalse(profile.isEmailVerified)
        XCTAssertNil(profile.createdAt)
        XCTAssertNil(profile.displayName)
        XCTAssertTrue(try decode(#"{"email":"e","email_verified":true}"#).isEmailVerified)
        XCTAssertTrue(try decode(#"{"email":"e","emailVerified":true}"#).isEmailVerified)
    }

    func testUnixTimestampAndInvalidDate() throws {
        XCTAssertEqual(
            try decode(#"{"email":"e","createdAt":1767323045}"#).createdAt,
            Date(timeIntervalSince1970: 1_767_323_045))
        XCTAssertThrowsError(try decode(#"{"email":"e","createdAt":"yesterday"}"#))
        XCTAssertThrowsError(try decode(#"{"name":"no email"}"#))
    }

    func testEncodingRoundTrips() throws {
        let original = AuthUserProfile(
            id: .uuid(UUID()), email: "ada@example.com", name: "Ada", username: "ada",
            isAdmin: true, isEmailVerified: true, createdAt: Date(timeIntervalSince1970: 1_767_323_045.5))

        let decoded = try JSONDecoder().decode(AuthUserProfile.self, from: JSONEncoder().encode(original))

        XCTAssertEqual(decoded, original)
        let integer = AuthUserProfile(id: .integer(3), email: "e")
        XCTAssertEqual(try JSONDecoder().decode(AuthUserProfile.self, from: JSONEncoder().encode(integer)), integer)
    }

    func testAuthUserIDFromText() {
        let uuid = UUID()
        XCTAssertEqual(AuthUserID(uuid.uuidString), .uuid(uuid))
        XCTAssertEqual(AuthUserID(uuid.uuidString.lowercased()).uuidValue, uuid)
        XCTAssertEqual(AuthUserID("abc"), .string("abc"))
        XCTAssertEqual("\(AuthUserID.integer(9))", "9")
    }

    // MARK: Client

    private func makeClient(
        _ network: RecordingNetworkClient,
        endpoints: AuthEndpoints = .default,
        mapping: ResponseMappingConfiguration? = nil
    ) throws -> AuthClient {
        let config = try AuthConfig(
            baseURL: XCTUnwrap(URL(string: "https://auth.example.invalid")),
            endpoints: endpoints,
            responseMapping: mapping
        )
        return AuthClient(config: config, networkClient: network)
    }

    func testFetchUserProfileUsesBearerHeaderAndProfileEndpoint() async throws {
        let network = RecordingNetworkClient()
        network.enqueue(json: #"{"id":"0E0F0A3C-6E55-4D6B-9B8A-3F1E5B1E7C11","email":"ada@example.com","name":"Ada","isEmailVerified":true}"#)
        let client = try makeClient(network, endpoints: AuthEndpoints(profile: "me"))

        let profile = try await client.fetchUserProfile(token: AuthToken(accessToken: "profile-token"))

        XCTAssertEqual(profile.name, "Ada")
        XCTAssertTrue(profile.isEmailVerified)
        XCTAssertEqual(network.requests.first?.url.path, "/me")
        XCTAssertEqual(network.requests.first?.method, .GET)
        XCTAssertEqual(network.requests.first?.headers["Authorization"], "Bearer profile-token")
    }

    func testFetchUserProfileDefaultsToProfilePath() async throws {
        let network = RecordingNetworkClient()
        network.enqueue(json: #"{"email":"e"}"#)
        let client = try makeClient(network)

        _ = try await client.fetchUserProfile(token: AuthToken(accessToken: "t"))

        XCTAssertEqual(network.requests.first?.url.path, "/profile")
    }

    func testFetchUserProfileHonorsUserProfileMapping() async throws {
        let network = RecordingNetworkClient()
        network.enqueue(json: #"""
        {"data":{"id":"ignored","uid":77,"mail":"mapped@example.com","handle":"ada","roles":{"admin":true},
                 "name":"Ada","is_email_verified":true,"created_at":"2026-01-02T03:04:05Z"}}
        """#)
        network.enqueue(json: #"{"data":{"uid":1}}"#)
        let mapping = ResponseMappingConfiguration(userProfile: UserProfileMapping(
            userIdPath: "data.uid", emailPath: "data.mail", usernamePath: "data.handle",
            userObjectPath: "data", isAdminPath: "data.roles.admin"))
        let client = try makeClient(network, mapping: mapping)
        let token = AuthToken(accessToken: "t")

        let profile = try await client.fetchUserProfile(token: token)

        XCTAssertEqual(profile.id, .integer(77))
        XCTAssertEqual(profile.email, "mapped@example.com")
        XCTAssertEqual(profile.username, "ada")
        XCTAssertEqual(profile.name, "Ada")
        XCTAssertTrue(profile.isAdmin)
        XCTAssertTrue(profile.isEmailVerified)
        XCTAssertNotNil(profile.createdAt)

        do {
            _ = try await client.fetchUserProfile(token: token)
            XCTFail("Expected decodingError for a profile without an email")
        } catch AuthError.decodingError {
            // Expected.
        }
    }

    func testDefaultFetchUserProfileBridgesFromGetProfile() async throws {
        let legacy = try JSONDecoder().decode(UserProfile.self, from: Data(
            #"{"id":5,"username":"ada","email":"ada@example.com","is_admin":true,"created_at":"2026-01-02T03:04:05Z"}"#.utf8))
        let client = LegacyProfileClient(profile: legacy)

        let profile = try await client.fetchUserProfile(token: AuthToken(accessToken: "t"))

        XCTAssertEqual(profile.id, .integer(5))
        XCTAssertEqual(profile.username, "ada")
        XCTAssertEqual(profile.email, "ada@example.com")
        XCTAssertTrue(profile.isAdmin)
        XCTAssertFalse(profile.isEmailVerified)
        XCTAssertEqual(profile.createdAt, Date(timeIntervalSince1970: 1_767_323_045))
    }

    func testUnsupportedClientsReportGetProfileThroughFetchUserProfile() async {
        do {
            _ = try await ScriptedAuthClient().fetchUserProfile(token: AuthToken(accessToken: "t"))
            XCTFail("Expected configurationError")
        } catch AuthError.configurationError(let message) {
            XCTAssertEqual(message, "getProfile is not supported by ScriptedAuthClient")
        } catch {
            XCTFail("Unexpected error \(error)")
        }
    }
}

private struct LegacyProfileClient: AuthClientProtocol {
    let profile: UserProfile

    func login(credentials: AuthCredentials) async throws -> AuthToken { ScriptedAuthClient.defaultToken }
    func register(registration: AuthRegistration) async throws -> AuthToken { ScriptedAuthClient.defaultToken }
    func refreshToken(_ token: AuthToken) async throws -> AuthToken { token }
    func logout(token: AuthToken) async throws {}
    func validateToken(_ token: AuthToken) async throws -> Bool { true }
    func getProfile(token: AuthToken) async throws -> UserProfile { profile }
}
