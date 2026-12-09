#if !os(Linux)
import XCTest
@testable import AuthKit
import AuthKitTesting

/// Answers requests from a handler without touching the network.
private final class StubURLProtocol: URLProtocol {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var recorded: [URLRequest] = []
    nonisolated(unsafe) private static var handler: (@Sendable (URLRequest, Int) -> Int)?
    nonisolated(unsafe) private static var beforeReply: (@Sendable (Int) async -> Void)?

    static func reset(
        beforeReply: (@Sendable (Int) async -> Void)? = nil,
        handler: @escaping @Sendable (URLRequest, Int) -> Int
    ) {
        lock.lock()
        defer { lock.unlock() }
        recorded = []
        self.handler = handler
        self.beforeReply = beforeReply
    }

    static var bearers: [String?] {
        lock.lock()
        defer { lock.unlock() }
        return recorded.map { $0.value(forHTTPHeaderField: "Authorization") }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lock.lock()
        Self.recorded.append(request)
        let count = Self.recorded.count
        let handler = Self.handler
        let beforeReply = Self.beforeReply
        Self.lock.unlock()

        let request = request
        Task {
            await beforeReply?(count)
            let status = handler?(request, count) ?? 500
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            self.client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            self.client?.urlProtocol(self, didLoad: Data("body".utf8))
            self.client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}
}

@MainActor
final class ScopedURLSessionWrapperTests: XCTestCase {
    private var client: ScriptedAuthClient!
    private var storage: InMemoryTokenStorage!
    private var manager: AuthManager!
    private let url = URL(string: "https://api.example.invalid/resource")!
    private let credentials = AuthCredentials(username: "user", password: "pass")

    private var stubbedConfiguration: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.authKitIsolated()
        configuration.protocolClasses = [StubURLProtocol.self]
        return configuration
    }

    override func setUp() async throws {
        try await super.setUp()
        client = ScriptedAuthClient(
            login: { _ in AuthToken(accessToken: "access-1", refreshToken: "refresh-1", expiresIn: 3600) },
            refresh: { old in
                let next = (Int(old.accessToken.split(separator: "-").last ?? "") ?? 0) + 1
                return AuthToken(accessToken: "access-\(next)", refreshToken: old.refreshToken, expiresIn: 3600)
            }
        )
        storage = InMemoryTokenStorage()
        manager = AuthManager(
            client: client, storage: storage,
            requestTransport: { _ in throw AuthError.invalidResponse },
            logger: SilentAuthLogger())
        await manager.waitForInitialTokenLoad()
        StubURLProtocol.reset { _, _ in 200 }
    }

    private func signIn() async throws {
        try await manager.login(credentials: credentials)
    }

    private func status(_ response: URLResponse) -> Int? {
        (response as? HTTPURLResponse)?.statusCode
    }

    // MARK: AuthenticatedURLSession

    func testAuthenticatedSessionInjectsTheSessionCredential() async throws {
        try await signIn()
        let session = manager.createAuthenticatedURLSession(configuration: stubbedConfiguration)

        let (data, response) = try await session.data(from: url)

        XCTAssertEqual(status(response), 200)
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "body")
        XCTAssertEqual(StubURLProtocol.bearers, ["Bearer access-1"])
    }

    func testAuthenticatedSessionSendsWithoutCredentialWhenSignedOut() async throws {
        let session = manager.createAuthenticatedURLSession(configuration: stubbedConfiguration)

        let (_, response) = try await session.data(from: url)

        XCTAssertEqual(status(response), 200)
        XCTAssertEqual(StubURLProtocol.bearers, [nil])
    }

    func testAuthenticatedSession401RefreshesAndRetriesOnce() async throws {
        try await signIn()
        StubURLProtocol.reset { _, count in count == 1 ? 401 : 200 }
        let session = manager.createAuthenticatedURLSession(configuration: stubbedConfiguration)

        let (_, response) = try await session.data(from: url)

        XCTAssertEqual(status(response), 200)
        XCTAssertEqual(StubURLProtocol.bearers, ["Bearer access-1", "Bearer access-2"])
        let refreshes = await client.refreshCalls.count
        XCTAssertEqual(refreshes, 1)
    }

    func testAuthenticatedSessionReturnsFinal401WithoutEndingTheSession() async throws {
        try await signIn()
        StubURLProtocol.reset { _, _ in 401 }
        let session = manager.createAuthenticatedURLSession(configuration: stubbedConfiguration)

        let (_, response) = try await session.data(from: url)

        XCTAssertEqual(status(response), 401, "The wrapper returns the response instead of throwing")
        XCTAssertEqual(StubURLProtocol.bearers, ["Bearer access-1", "Bearer access-2"])
        // A host that keeps answering 401 must not be able to sign the user out.
        XCTAssertTrue(manager.isAuthenticated)
        XCTAssertEqual(manager.currentToken?.accessToken, "access-2")
        let logouts = await client.logoutCalls.count
        XCTAssertEqual(logouts, 0)
        let stored = await storage.token
        XCTAssertNotNil(stored)
    }

    func testAuthenticatedSessionSendsCallerAuthorizationUnchangedAndNeverRecovers() async throws {
        try await signIn()
        StubURLProtocol.reset { _, _ in 401 }
        let session = manager.createAuthenticatedURLSession(configuration: stubbedConfiguration)
        var request = URLRequest(url: url)
        request.setValue("Bearer third-party-token", forHTTPHeaderField: "authorization")

        let (_, response) = try await session.data(for: request)
        let (_, uploadResponse) = try await session.upload(for: request, from: Data("payload".utf8))

        XCTAssertEqual(status(response), 401)
        XCTAssertEqual(status(uploadResponse), 401)
        XCTAssertEqual(StubURLProtocol.bearers, ["Bearer third-party-token", "Bearer third-party-token"])
        let refreshes = await client.refreshCalls.count
        XCTAssertEqual(refreshes, 0)
        XCTAssertEqual(manager.currentToken?.accessToken, "access-1")
    }

    func testAuthenticatedSessionRetryOn401FalseLeavesTheSessionAlone() async throws {
        try await signIn()
        StubURLProtocol.reset { _, _ in 401 }
        let session = manager.createAuthenticatedURLSession(configuration: stubbedConfiguration)

        let (_, response) = try await session.data(from: url, retryOn401: false)

        XCTAssertEqual(status(response), 401)
        XCTAssertEqual(StubURLProtocol.bearers.count, 1)
        let refreshes = await client.refreshCalls.count
        XCTAssertEqual(refreshes, 0)
        XCTAssertTrue(manager.isAuthenticated)
    }

    func testAuthenticatedSession401ForAReplacedSessionChangesNothing() async throws {
        try await signIn()
        let manager = manager!
        let credentials = credentials
        StubURLProtocol.reset(
            beforeReply: { _ in
                // The user signs in again while the request is in flight.
                try? await manager.login(credentials: credentials)
            },
            handler: { _, _ in 401 }
        )
        let session = manager.createAuthenticatedURLSession(configuration: stubbedConfiguration)

        let (_, response) = try await session.data(from: url)

        XCTAssertEqual(status(response), 401)
        XCTAssertEqual(StubURLProtocol.bearers.count, 1, "A replaced session's 401 is never retried")
        let refreshes = await client.refreshCalls.count
        let logouts = await client.logoutCalls.count
        XCTAssertEqual(refreshes, 0)
        XCTAssertEqual(logouts, 0)
        XCTAssertTrue(manager.isAuthenticated)
    }

    func testAuthenticatedSessionUploadRecoversToo() async throws {
        try await signIn()
        StubURLProtocol.reset { _, count in count == 1 ? 401 : 200 }
        let session = manager.createAuthenticatedURLSession(configuration: stubbedConfiguration)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"

        let (_, response) = try await session.upload(for: request, from: Data("payload".utf8))

        XCTAssertEqual(status(response), 200)
        XCTAssertEqual(StubURLProtocol.bearers, ["Bearer access-1", "Bearer access-2"])
    }

    func testClosureBasedSessionKeepsItsLegacyRetry() async throws {
        let refreshed = LockedFlag()
        StubURLProtocol.reset { _, count in count == 1 ? 401 : 200 }
        let session = AuthenticatedURLSession(
            configuration: stubbedConfiguration,
            tokenProvider: { refreshed.value ? "new" : "old" },
            onUnauthorized: { refreshed.set() }
        )

        let (_, response) = try await session.data(from: url)

        XCTAssertEqual(status(response), 200)
        XCTAssertEqual(StubURLProtocol.bearers, ["Bearer old", "Bearer new"])
    }

    // MARK: InterceptedURLSession

    func testDefaultInterceptedSessionRecoversLikeTheAuthorizer() async throws {
        try await signIn()
        StubURLProtocol.reset { _, count in count == 1 ? 401 : 200 }
        let session = manager.createInterceptedURLSession(configuration: stubbedConfiguration)

        let (_, response) = try await session.data(from: url)

        XCTAssertEqual(status(response), 200)
        XCTAssertEqual(StubURLProtocol.bearers, ["Bearer access-1", "Bearer access-2"])
        let refreshes = await client.refreshCalls.count
        XCTAssertEqual(refreshes, 1)
    }

    func testDefaultInterceptedSessionLeavesCallerAuthorizationAndSessionAlone() async throws {
        try await signIn()
        StubURLProtocol.reset { _, _ in 401 }
        let session = manager.createInterceptedURLSession(configuration: stubbedConfiguration)
        var own = URLRequest(url: url)
        own.setValue("Bearer third-party-token", forHTTPHeaderField: "Authorization")

        let (_, ownResponse) = try await session.data(for: own)
        let (_, sessionResponse) = try await session.data(from: url)

        XCTAssertEqual(status(ownResponse), 401)
        XCTAssertEqual(status(sessionResponse), 401)
        XCTAssertEqual(
            StubURLProtocol.bearers, ["Bearer third-party-token", "Bearer access-1", "Bearer access-2"])
        XCTAssertTrue(manager.isAuthenticated, "A repeated 401 never signs the user out")
        let logouts = await client.logoutCalls.count
        XCTAssertEqual(logouts, 0)
    }

    func testCustomInterceptorRetriesAreCapped() async throws {
        StubURLProtocol.reset { _, _ in 401 }
        let session = InterceptedURLSession(
            configuration: stubbedConfiguration, interceptor: AlwaysRetryInterceptor())

        let (_, response) = try await session.data(from: url)

        XCTAssertEqual(status(response), 401)
        XCTAssertEqual(StubURLProtocol.bearers.count, 2, "One retry, however often the interceptor asks")

        StubURLProtocol.reset { _, _ in 401 }
        let patient = InterceptedURLSession(
            configuration: stubbedConfiguration, interceptor: AlwaysRetryInterceptor(), maxRetryCount: 3)
        _ = try await patient.data(from: url)
        XCTAssertEqual(StubURLProtocol.bearers.count, 4)
    }

    // MARK: Bearer-scoped integrations

    func testRequestInterceptorRefreshesOnlyForTheCurrentBearer() async throws {
        try await signIn()
        let interceptor = manager.createRequestInterceptor()
        let unauthorized = HTTPURLResponse(url: url, statusCode: 401, httpVersion: nil, headerFields: nil)!
        var stale = URLRequest(url: url)
        stale.setValue("Bearer some-older-token", forHTTPHeaderField: "Authorization")
        var current = URLRequest(url: url)
        current.setValue("Bearer access-1", forHTTPHeaderField: "Authorization")
        let anonymous = URLRequest(url: url)

        let retriesStale = await interceptor.retry(stale, for: unauthorized, dueTo: nil)
        let retriesAnonymous = await interceptor.retry(anonymous, for: unauthorized, dueTo: nil)
        let refreshesBefore = await client.refreshCalls.count
        let retriesCurrent = await interceptor.retry(current, for: unauthorized, dueTo: nil)
        let refreshesAfter = await client.refreshCalls.count

        XCTAssertFalse(retriesStale)
        XCTAssertFalse(retriesAnonymous)
        XCTAssertEqual(refreshesBefore, 0)
        XCTAssertTrue(retriesCurrent)
        XCTAssertEqual(refreshesAfter, 1)
        XCTAssertEqual(manager.currentToken?.accessToken, "access-2")
    }

    func testAdvancedURLProtocolConfigurationRefreshesOnlyForTheCurrentBearer() async throws {
        try await signIn()
        let configuration = manager.advancedURLProtocolConfiguration(shouldInterceptRequest: nil)
        let onUnauthorized = try XCTUnwrap(configuration.onUnauthorized)

        let retriesStale = try await onUnauthorized("some-older-token")
        let retriesAnonymous = try await onUnauthorized(nil)
        let refreshesBefore = await client.refreshCalls.count
        let retriesCurrent = try await onUnauthorized("access-1")
        let refreshesAfter = await client.refreshCalls.count

        XCTAssertFalse(retriesStale)
        XCTAssertFalse(retriesAnonymous)
        XCTAssertEqual(refreshesBefore, 0)
        XCTAssertTrue(retriesCurrent)
        XCTAssertEqual(refreshesAfter, 1)
        XCTAssertNil(configuration.onTokenRefresh)
    }

    func testBearerTokenParsing() {
        var request = URLRequest(url: url)
        XCTAssertNil(request.bearerToken)
        request.setValue("Bearer abc", forHTTPHeaderField: "Authorization")
        XCTAssertEqual(request.bearerToken, "abc")
        request.setValue("bearer  spaced ", forHTTPHeaderField: "authorization")
        XCTAssertEqual(request.bearerToken, "spaced")
        request.setValue("Basic abc", forHTTPHeaderField: "Authorization")
        XCTAssertNil(request.bearerToken)
        request.setValue("Bearer ", forHTTPHeaderField: "Authorization")
        XCTAssertNil(request.bearerToken)
    }
}

private struct AlwaysRetryInterceptor: AuthRequestInterceptor {
    func adapt(_ request: URLRequest) async throws -> URLRequest { request }
    func retry(_ request: URLRequest, for response: HTTPURLResponse, dueTo error: Error?) async -> Bool { true }
}

private final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = false

    var value: Bool {
        lock.lock()
        defer { lock.unlock() }
        return flag
    }

    func set() {
        lock.lock()
        defer { lock.unlock() }
        flag = true
    }
}
#endif
