#if !os(Linux)
import XCTest
@testable import AuthKit

/// Answers requests with canned responses and records what was sent.
private final class RubyServerStubProtocol: URLProtocol {
    struct Reply {
        var status: Int
        var json: String
    }

    struct Recorded {
        let request: URLRequest
        let body: Data?

        var path: String { request.url?.path ?? "" }
        var method: String { request.httpMethod ?? "" }
        func header(_ name: String) -> String? { request.value(forHTTPHeaderField: name) }
        var jsonBody: [String: Any]? {
            body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        }
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var recorded: [Recorded] = []
    nonisolated(unsafe) private static var reply: (@Sendable (URLRequest) -> Reply)?

    static func reset(reply: @escaping @Sendable (URLRequest) -> Reply) {
        lock.lock()
        defer { lock.unlock() }
        recorded = []
        self.reply = reply
    }

    static var requests: [Recorded] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        // URLSession moves an upload body into a stream before it reaches a protocol.
        let body = request.httpBody ?? request.httpBodyStream.map(Self.read)
        Self.lock.lock()
        Self.recorded.append(Recorded(request: request, body: body))
        let reply = Self.reply?(request) ?? Reply(status: 500, json: "{}")
        Self.lock.unlock()

        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: reply.status,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(reply.json.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func read(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(buffer, count: count)
        }
        return data
    }
}

/// Exercises the `rubyAuthServer` presets against responses shaped like the
/// Ruby/Sinatra auth server's (`services/auth-server/app.rb`), through a real
/// `URLSessionNetworkClient`.
final class RubyAuthServerPresetTests: XCTestCase {
    private let baseURL = URL(string: "https://auth.example.com")!
    private var session: URLSession!

    override func setUp() {
        super.setUp()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RubyServerStubProtocol.self]
        session = URLSession(configuration: configuration)
    }

    override func tearDown() {
        session.invalidateAndCancel()
        session = nil
        super.tearDown()
    }

    private func makeClient(config: AuthConfig? = nil) throws -> AuthClient {
        let config = try config ?? AuthConfig.rubyAuthServer(baseURL: baseURL)
        return AuthClient(config: config, networkClient: URLSessionNetworkClient(session: session))
    }

    private static let oauthTokenResponse = """
        {"access_token":"access-2","token_type":"Bearer","expires_in":3600,\
        "refresh_token":"refresh-2","scope":"read write"}
        """

    // MARK: - Password grant

    func testLoginPostsPasswordGrantToTokenEndpoint() async throws {
        RubyServerStubProtocol.reset { _ in .init(status: 200, json: Self.oauthTokenResponse) }
        let client = try makeClient()

        let token = try await client.login(credentials: AuthCredentials(username: "reid", password: "s3cret!"))

        let request = try XCTUnwrap(RubyServerStubProtocol.requests.first)
        XCTAssertEqual(RubyServerStubProtocol.requests.count, 1)
        XCTAssertEqual(request.method, "POST")
        XCTAssertEqual(request.path, "/oauth/token")
        XCTAssertEqual(request.header("X-API-Version"), "2")
        XCTAssertEqual(request.header("Content-Type"), "application/json")
        XCTAssertNil(request.header("Authorization"))
        let body = try XCTUnwrap(request.jsonBody)
        XCTAssertEqual(body as NSDictionary, [
            "grant_type": "password", "username": "reid", "password": "s3cret!",
        ] as NSDictionary)

        XCTAssertEqual(token.accessToken, "access-2")
        XCTAssertEqual(token.refreshToken, "refresh-2")
        XCTAssertEqual(token.tokenType, "Bearer")
        XCTAssertEqual(token.expiresIn, 3600)
        XCTAssertEqual(token.scope, "read write")
    }

    func testRejectedPasswordGrantSurfacesTheOAuthError() async throws {
        // The token endpoint answers bad credentials with 400 invalid_grant, not 401.
        RubyServerStubProtocol.reset { _ in
            .init(status: 400, json: #"{"error":"invalid_grant","error_description":"Invalid credentials"}"#)
        }
        let client = try makeClient()

        do {
            _ = try await client.login(credentials: AuthCredentials(username: "reid", password: "wrong"))
            XCTFail("Expected the login to fail")
        } catch AuthError.serverError(let status, let message) {
            XCTAssertEqual(status, 400)
            XCTAssertTrue(message?.contains("invalid_grant") == true)
        }
    }

    // MARK: - Refresh grant

    func testRefreshPostsRefreshGrantAndKeepsTheRotatedToken() async throws {
        RubyServerStubProtocol.reset { _ in .init(status: 200, json: Self.oauthTokenResponse) }
        let client = try makeClient()
        let current = AuthToken(accessToken: "access-1", refreshToken: "refresh-1", expiresIn: 3600, userId: "7")

        let refreshed = try await client.refreshToken(current)

        let request = try XCTUnwrap(RubyServerStubProtocol.requests.first)
        XCTAssertEqual(request.method, "POST")
        XCTAssertEqual(request.path, "/oauth/token")
        XCTAssertEqual(request.header("X-API-Version"), "2")
        let body = try XCTUnwrap(request.jsonBody)
        XCTAssertEqual(body as NSDictionary, [
            "grant_type": "refresh_token", "refresh_token": "refresh-1",
        ] as NSDictionary)

        XCTAssertEqual(refreshed.accessToken, "access-2")
        XCTAssertEqual(refreshed.refreshToken, "refresh-2", "the server rotates refresh tokens")
        XCTAssertEqual(refreshed.userId, "7")
    }

    // MARK: - Profile

    func testProfileDecodesTheServerShapeIncludingIsAdmin() async throws {
        RubyServerStubProtocol.reset { _ in
            .init(status: 200, json: #"{"username":"reid","email":"reid@example.com","id":42,"is_admin":true}"#)
        }
        let client = try makeClient()
        let token = AuthToken(accessToken: "access-1")

        let profile = try await client.getProfile(token: token)
        let flexible = try await client.fetchUserProfile(token: token)

        XCTAssertEqual(profile.id, 42)
        XCTAssertEqual(profile.username, "reid")
        XCTAssertEqual(profile.email, "reid@example.com")
        XCTAssertTrue(profile.isAdmin)
        XCTAssertNil(profile.createdAt)
        XCTAssertTrue(flexible.isAdmin)
        XCTAssertEqual(flexible.email, "reid@example.com")

        for request in RubyServerStubProtocol.requests {
            XCTAssertEqual(request.method, "GET")
            XCTAssertEqual(request.path, "/profile")
            XCTAssertEqual(request.header("Authorization"), "Bearer access-1")
            XCTAssertEqual(request.header("X-API-Version"), "2")
        }
        XCTAssertEqual(RubyServerStubProtocol.requests.count, 2)
    }

    // MARK: - Logout and validation

    func testLogoutPostsToLogout() async throws {
        RubyServerStubProtocol.reset { _ in .init(status: 200, json: #"{"message":"Logged out successfully"}"#) }
        let client = try makeClient()

        try await client.logout(token: AuthToken(accessToken: "access-1"))

        let request = try XCTUnwrap(RubyServerStubProtocol.requests.first)
        XCTAssertEqual(request.method, "POST")
        XCTAssertEqual(request.path, "/logout")
        XCTAssertEqual(request.header("Authorization"), "Bearer access-1")
        XCTAssertEqual(request.header("X-API-Version"), "2")
    }

    func testValidateUsesVerifyAndReadsTheValidField() async throws {
        RubyServerStubProtocol.reset { request in
            request.value(forHTTPHeaderField: "Authorization") == "Bearer good"
                ? .init(status: 200, json: #"{"valid":true,"user_id":42}"#)
                : .init(status: 401, json: #"{"error":"Unauthorized"}"#)
        }
        let client = try makeClient()

        let valid = try await client.validateToken(AuthToken(accessToken: "good"))
        let invalid = try await client.validateToken(AuthToken(accessToken: "bad"))

        XCTAssertTrue(valid)
        XCTAssertFalse(invalid)
        XCTAssertEqual(RubyServerStubProtocol.requests.map(\.path), ["/verify", "/verify"])
        XCTAssertEqual(RubyServerStubProtocol.requests.map(\.method), ["GET", "GET"])
    }

    // MARK: - Backward compatibility

    func testDefaultConfigurationKeepsItsRoutesBodiesAndHeaders() async throws {
        RubyServerStubProtocol.reset { _ in .init(status: 200, json: Self.oauthTokenResponse) }
        let client = try makeClient(config: AuthConfig(baseURL: baseURL))

        _ = try await client.login(credentials: AuthCredentials(username: "reid", password: "s3cret!"))
        _ = try await client.refreshToken(AuthToken(accessToken: "access-1", refreshToken: "refresh-1"))

        let requests = RubyServerStubProtocol.requests
        XCTAssertEqual(requests.map(\.path), ["/auth/login", "/auth/refresh"])
        XCTAssertEqual(requests[0].jsonBody as NSDictionary?, ["username": "reid", "password": "s3cret!"] as NSDictionary)
        XCTAssertEqual(requests[1].jsonBody as NSDictionary?, ["refresh_token": "refresh-1"] as NSDictionary)
        XCTAssertTrue(requests.allSatisfy { $0.header("X-API-Version") == nil })
    }
}

/// Unit checks on the preset values and the header merge.
final class RubyAuthServerPresetValueTests: XCTestCase {
    func testPresetEndpointsMatchTheServerRoutes() {
        let endpoints = AuthEndpoints.rubyAuthServer
        XCTAssertEqual(endpoints.login, "/oauth/token")
        XCTAssertEqual(endpoints.refresh, "/oauth/token")
        XCTAssertEqual(endpoints.register, "/register")
        XCTAssertEqual(endpoints.logout, "/logout")
        XCTAssertEqual(endpoints.validate, "/verify")
        XCTAssertEqual(endpoints.profile, "/profile")
        XCTAssertEqual(endpoints.adminUsers, "/admin/users")
        XCTAssertEqual(endpoints.resetPassword, "/reset_password")
        XCTAssertEqual(endpoints.changePassword, "/change_password")
    }

    func testPresetConfiguration() throws {
        let config = try AuthConfig.rubyAuthServer()
        XCTAssertEqual(config.baseURL.absoluteString, "https://auth.reidchatham.com")
        XCTAssertEqual(config.additionalHeaders, ["X-API-Version": "2"])
        XCTAssertEqual(config.tokenValidation, .requiresValidField)
        XCTAssertEqual(config.requestBodies, .rubyAuthServer)
        XCTAssertEqual(config.endpoints, .rubyAuthServer)
    }

    func testDefaultsAreUnchanged() throws {
        let config = try AuthConfig(baseURL: URL(string: "https://api.example.com")!)
        XCTAssertEqual(config.additionalHeaders, [:])
        XCTAssertNil(config.headers())
        XCTAssertNil(AuthRequestBodyMapping.authKit.loginGrantType)
        XCTAssertNil(AuthRequestBodyMapping.authKit.refreshGrantType)
        XCTAssertEqual(AuthEndpoints.default.login, "/auth/login")
        XCTAssertEqual(AuthEndpoints.default.refresh, "/auth/refresh")
    }

    func testRequestHeadersOverrideConfiguredHeadersCaseInsensitively() throws {
        let config = try AuthConfig(
            baseURL: URL(string: "https://api.example.com")!,
            additionalHeaders: ["authorization": "Bearer configured", "X-API-Version": "2"]
        )
        XCTAssertEqual(config.headers(["Authorization": "Bearer request"]), [
            "Authorization": "Bearer request", "X-API-Version": "2",
        ])
    }

    func testResetPasswordSendsPassword() throws {
        let data = try AuthRequestBodyMapping.rubyAuthServer.resetPasswordBody(token: "t", newPassword: "n")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: String])
        XCTAssertEqual(body, ["token": "t", "password": "n"])
    }

    func testRefreshGrantRejectsAGrantTypeTokenKey() {
        var mapping = AuthRequestBodyMapping.rubyAuthServer
        mapping.refreshTokenKey = "grant_type"
        XCTAssertThrowsError(try mapping.refreshBody(refreshToken: "r"))
    }
}
#endif
