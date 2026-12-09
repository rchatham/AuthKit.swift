import XCTest
@testable import AuthKit
import AuthKitTesting

/// Records requests on the main actor and answers each one from a handler.
@MainActor
private final class ScriptedTransport {
    private(set) var requests: [URLRequest] = []
    var handler: @MainActor (URLRequest, Int) async throws -> (Int, Data) = { _, _ in (200, Data()) }

    var bearers: [String?] { requests.map { $0.value(forHTTPHeaderField: "Authorization") } }

    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        let (status, data) = try await handler(request, requests.count)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        return (data, response)
    }
}

private struct DispatchAbandoned: Error, Equatable {}

@MainActor
final class SessionScopedAuthorizerTests: XCTestCase {
    private var client: ScriptedAuthClient!
    private var storage: InMemoryTokenStorage!
    private var manager: AuthManager!
    private var transport: ScriptedTransport!
    private let request = URLRequest(url: URL(string: "https://api.example.invalid/resource")!)
    private let credentials = AuthCredentials(username: "user", password: "pass")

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
        transport = ScriptedTransport()
        manager = AuthManager(
            client: client, storage: storage,
            requestTransport: { _ in throw AuthError.invalidResponse },
            logger: SilentAuthLogger())
        await manager.waitForInitialTokenLoad()
    }

    private func signIn() async throws {
        try await manager.login(credentials: credentials)
        XCTAssertNotNil(manager.credentialSnapshot())
    }

    private func makeAuthorizer(
        endsSession: Bool = true,
        validateDispatch: @escaping SessionScopedAuthorizer.DispatchValidation = {}
    ) -> SessionScopedAuthorizer {
        SessionScopedAuthorizer(
            authority: manager,
            options: .init(endsSessionOnFinalRejection: endsSession),
            logger: SilentAuthLogger(),
            validateDispatch: validateDispatch)
    }

    private func perform(
        _ authorizer: SessionScopedAuthorizer,
        request: URLRequest? = nil,
        replayGuard: AuthRequestReplayGuard = AuthRequestReplayGuard()
    ) async throws -> (Data, HTTPURLResponse) {
        let transport = transport!
        return try await authorizer.perform(request ?? self.request, replayGuard: replayGuard) { request in
            try await transport.send(request)
        }
    }

    private func assertThrows<T>(
        _ expected: AuthError,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ operation: () async throws -> T
    ) async {
        do {
            _ = try await operation()
            XCTFail("Expected \(expected)", file: file, line: line)
        } catch let error as AuthError {
            switch (error, expected) {
            case (.unauthorized, .unauthorized), (.tokenExpired, .tokenExpired),
                 (.noToken, .noToken), (.invalidResponse, .invalidResponse):
                break
            default:
                XCTFail("Expected \(expected), got \(error)", file: file, line: line)
            }
        } catch {
            XCTFail("Expected \(expected), got \(error)", file: file, line: line)
        }
    }

    // MARK: Dispatch

    func testAuthorizedRequestIsSentOnceWithTheSessionCredential() async throws {
        try await signIn()

        let (_, response) = try await perform(makeAuthorizer())

        XCTAssertEqual(response.statusCode, 200)
        XCTAssertEqual(transport.bearers, ["Bearer access-1"])
        let refreshes = await client.refreshCalls.count
        XCTAssertEqual(refreshes, 0)
    }

    func testNoSessionThrowsNoTokenWithoutDispatching() async {
        await assertThrows(.noToken) { try await self.perform(self.makeAuthorizer()) }
        XCTAssertTrue(transport.requests.isEmpty)
    }

    func testNonUnauthorizedStatusIsReturnedAsIs() async throws {
        try await signIn()
        transport.handler = { _, _ in (503, Data("down".utf8)) }

        let (data, response) = try await perform(makeAuthorizer())

        XCTAssertEqual(response.statusCode, 503)
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "down")
        XCTAssertEqual(transport.requests.count, 1)
        XCTAssertTrue(manager.isAuthenticated)
    }

    func testTransportErrorsPassThroughUnchanged() async throws {
        try await signIn()
        transport.handler = { _, _ in throw URLError(.timedOut) }

        do {
            _ = try await perform(makeAuthorizer())
            XCTFail("Expected URLError")
        } catch let error as URLError {
            XCTAssertEqual(error.code, .timedOut)
        }
        XCTAssertTrue(manager.isAuthenticated)
    }

    // MARK: Current credential rejected

    func testCurrent401RefreshesThatSessionAndRetriesOnce() async throws {
        try await signIn()
        transport.handler = { _, count in (count == 1 ? 401 : 200, Data()) }

        let (_, response) = try await perform(makeAuthorizer())

        XCTAssertEqual(response.statusCode, 200)
        XCTAssertEqual(transport.bearers, ["Bearer access-1", "Bearer access-2"])
        let refreshes = await client.refreshCalls.count
        XCTAssertEqual(refreshes, 1)
        XCTAssertEqual(manager.currentToken?.accessToken, "access-2")
    }

    func testRetryKeepsMethodBodyAndHeaders() async throws {
        try await signIn()
        transport.handler = { _, count in (count == 1 ? 401 : 200, Data()) }
        var post = request
        post.httpMethod = "POST"
        post.httpBody = Data("payload".utf8)
        post.setValue("abc", forHTTPHeaderField: "X-Trace")

        _ = try await perform(makeAuthorizer(), request: post)

        let retry = try XCTUnwrap(transport.requests.last)
        XCTAssertEqual(retry.httpMethod, "POST")
        XCTAssertEqual(retry.httpBody, Data("payload".utf8))
        XCTAssertEqual(retry.value(forHTTPHeaderField: "X-Trace"), "abc")
    }

    func testSecond401EndsTheSessionAndReportsTokenExpired() async throws {
        try await signIn()
        transport.handler = { _, _ in (401, Data()) }

        await assertThrows(.tokenExpired) { try await self.perform(self.makeAuthorizer()) }

        XCTAssertEqual(transport.requests.count, 2)
        XCTAssertFalse(manager.isAuthenticated)
        XCTAssertEqual(manager.credentialReadiness, .unauthenticated)
        let stored = await storage.token
        XCTAssertNil(stored)
        let logouts = await client.logoutCalls.map(\.accessToken)
        XCTAssertEqual(logouts, ["access-2"])
    }

    func testSecond401WithoutEndingSessionReportsUnauthorizedAndKeepsSession() async throws {
        try await signIn()
        transport.handler = { _, _ in (401, Data()) }

        await assertThrows(.unauthorized) { try await self.perform(self.makeAuthorizer(endsSession: false)) }

        XCTAssertEqual(transport.requests.count, 2)
        XCTAssertTrue(manager.isAuthenticated)
        let logouts = await client.logoutCalls.count
        XCTAssertEqual(logouts, 0)
    }

    func testRefreshFailureEndsTheSessionAndReportsTokenExpired() async throws {
        try await signIn()
        await client.setRefresh { _ in throw AuthError.serverError(500, nil) }
        transport.handler = { _, _ in (401, Data()) }

        await assertThrows(.tokenExpired) { try await self.perform(self.makeAuthorizer()) }

        XCTAssertEqual(transport.requests.count, 1)
        XCTAssertFalse(manager.isAuthenticated)
        let stored = await storage.token
        XCTAssertNil(stored)
    }

    func testRemoteLogoutFailureStillReportsTokenExpiredAfterLocalCleanup() async throws {
        try await signIn()
        await client.setLogout { _ in throw AuthError.serverError(500, nil) }
        transport.handler = { _, _ in (401, Data()) }

        await assertThrows(.tokenExpired) { try await self.perform(self.makeAuthorizer()) }

        XCTAssertFalse(manager.isAuthenticated)
        let stored = await storage.token
        XCTAssertNil(stored)
    }

    func testUnrefreshableSession401EndsTheSessionWithoutRefreshing() async throws {
        await client.setLogin { _ in AuthToken(accessToken: "no-refresh") }
        try await signIn()
        XCTAssertEqual(manager.credentialSnapshot()?.isRefreshable, false)
        transport.handler = { _, _ in (401, Data()) }

        await assertThrows(.tokenExpired) { try await self.perform(self.makeAuthorizer()) }

        XCTAssertEqual(transport.requests.count, 1)
        let refreshes = await client.refreshCalls.count
        XCTAssertEqual(refreshes, 0)
        XCTAssertFalse(manager.isAuthenticated)
    }

    func testConcurrentRequestsShareOneRefresh() async throws {
        try await signIn()
        transport.handler = { request, _ in
            await Task.yield()
            return (request.value(forHTTPHeaderField: "Authorization") == "Bearer access-1" ? 401 : 200, Data())
        }
        let authorizer = makeAuthorizer()

        async let first = perform(authorizer)
        async let second = perform(authorizer)
        let statuses = try await [first.1.statusCode, second.1.statusCode]

        XCTAssertEqual(statuses, [200, 200])
        let refreshes = await client.refreshCalls.count
        XCTAssertEqual(refreshes, 1)
        XCTAssertEqual(transport.bearers.filter { $0 == "Bearer access-2" }.count, 2)
    }

    // MARK: Stale credential rejected

    func test401ForAnAlreadyRefreshedCredentialRetriesWithTheCurrentOneWithoutRefreshing() async throws {
        try await signIn()
        let manager = manager!
        transport.handler = { _, count in
            guard count == 1 else { return (200, Data()) }
            // Another request refreshes the session while this one is in flight.
            try await manager.refreshToken()
            return (401, Data())
        }

        let (_, response) = try await perform(makeAuthorizer())

        XCTAssertEqual(response.statusCode, 200)
        XCTAssertEqual(transport.bearers, ["Bearer access-1", "Bearer access-2"])
        let refreshes = await client.refreshCalls.count
        XCTAssertEqual(refreshes, 1, "Only the concurrent refresh; the authorizer must not refresh again")
        XCTAssertTrue(manager.isAuthenticated)
    }

    func test401ForAReplacedSessionNeitherRetriesRefreshesNorLogsOut() async throws {
        try await signIn()
        let manager = manager!
        let credentials = credentials
        transport.handler = { _, _ in
            // The user signs in again while the request is in flight: same bearer, new session.
            try await manager.login(credentials: credentials)
            return (401, Data())
        }

        await assertThrows(.unauthorized) { try await self.perform(self.makeAuthorizer()) }

        XCTAssertEqual(transport.requests.count, 1)
        let refreshes = await client.refreshCalls.count
        let logouts = await client.logoutCalls.count
        XCTAssertEqual(refreshes, 0)
        XCTAssertEqual(logouts, 0)
        XCTAssertTrue(manager.isAuthenticated)
        XCTAssertNotNil(manager.credentialSnapshot())
    }

    func test401AfterSignOutReportsUnauthorizedWithoutSideEffects() async throws {
        try await signIn()
        let manager = manager!
        transport.handler = { _, _ in
            try await manager.logout()
            return (401, Data())
        }

        await assertThrows(.unauthorized) { try await self.perform(self.makeAuthorizer()) }

        XCTAssertEqual(transport.requests.count, 1)
        let refreshes = await client.refreshCalls.count
        let logouts = await client.logoutCalls.count
        XCTAssertEqual(refreshes, 0)
        XCTAssertEqual(logouts, 1, "Only the user's own sign-out")
    }

    func test401WhileTheSessionIsSettlingReportsUnauthorizedWithoutSideEffects() async throws {
        try await signIn()
        let manager = manager!
        let credentials = credentials
        let loginStarted = expectation(description: "replacement login started")
        let (release, releaseContinuation) = AsyncStream<Void>.makeStream()
        await client.setLogin { _ in
            loginStarted.fulfill()
            for await _ in release { break }
            return AuthToken(accessToken: "access-9", refreshToken: "refresh-9", expiresIn: 3600)
        }
        var pendingLogin: Task<Void, Error>?
        transport.handler = { _, _ in
            pendingLogin = Task { @MainActor in try await manager.login(credentials: credentials) }
            await self.fulfillment(of: [loginStarted], timeout: 2)
            return (401, Data())
        }

        await assertThrows(.unauthorized) { try await self.perform(self.makeAuthorizer()) }

        XCTAssertEqual(manager.credentialReadiness, .settling)
        let refreshes = await client.refreshCalls.count
        let logouts = await client.logoutCalls.count
        XCTAssertEqual(refreshes, 0)
        XCTAssertEqual(logouts, 0)

        releaseContinuation.yield()
        try await pendingLogin?.value
        XCTAssertEqual(manager.currentToken?.accessToken, "access-9")
    }

    // MARK: Replay guard

    func testNonReplayableRequestIsNeverRetriedRefreshedOrLoggedOut() async throws {
        try await signIn()
        let replayGuard = AuthRequestReplayGuard()
        transport.handler = { _, _ in
            replayGuard.markNonReplayable()  // output escaped before the failure
            return (401, Data())
        }

        await assertThrows(.unauthorized) {
            try await self.perform(self.makeAuthorizer(), replayGuard: replayGuard)
        }

        XCTAssertEqual(transport.requests.count, 1)
        let refreshes = await client.refreshCalls.count
        XCTAssertEqual(refreshes, 0)
        XCTAssertTrue(manager.isAuthenticated)
        XCTAssertFalse(replayGuard.isReplayable)
    }

    func testCustomAuthorizationHeaderIsSentAsWrittenAndNeverRecovered() async throws {
        try await signIn()
        transport.handler = { _, _ in (401, Data()) }
        var custom = request
        custom.setValue("Bearer access-1", forHTTPHeaderField: "authorization")

        await assertThrows(.unauthorized) { try await self.perform(self.makeAuthorizer(), request: custom) }

        XCTAssertEqual(transport.bearers, ["Bearer access-1"])
        let refreshes = await client.refreshCalls.count
        XCTAssertEqual(refreshes, 0)
        XCTAssertTrue(manager.isAuthenticated)
    }

    // MARK: Cancellation and dispatch validation

    func testCancellationDuringRefreshPropagatesWithoutRetryOrLogout() async throws {
        try await signIn()
        let refreshStarted = expectation(description: "refresh started")
        let (release, releaseContinuation) = AsyncStream<Void>.makeStream()
        await client.setRefresh { old in
            refreshStarted.fulfill()
            for await _ in release { break }
            return AuthToken(accessToken: "access-2", refreshToken: old.refreshToken, expiresIn: 3600)
        }
        transport.handler = { _, _ in (401, Data()) }
        let authorizer = makeAuthorizer()

        let task = Task { @MainActor in try await self.perform(authorizer) }
        await fulfillment(of: [refreshStarted], timeout: 2)
        task.cancel()
        releaseContinuation.yield()

        do {
            _ = try await task.value
            XCTFail("Expected CancellationError")
        } catch is CancellationError {
            // Expected.
        }
        XCTAssertEqual(transport.requests.count, 1)
        let logouts = await client.logoutCalls.count
        XCTAssertEqual(logouts, 0)
    }

    func testDispatchValidationFailureBeforeSendingPreventsDispatch() async throws {
        try await signIn()
        let authorizer = makeAuthorizer(validateDispatch: { throw DispatchAbandoned() })

        do {
            _ = try await perform(authorizer)
            XCTFail("Expected DispatchAbandoned")
        } catch is DispatchAbandoned {
            // Expected: rethrown unchanged.
        }
        XCTAssertTrue(transport.requests.isEmpty)
    }

    func testDispatchValidationFailureAfterA401PreventsRecovery() async throws {
        try await signIn()
        var abandoned = false
        transport.handler = { _, _ in
            abandoned = true  // the user switched environment mid-request
            return (401, Data())
        }
        let authorizer = makeAuthorizer(validateDispatch: { if abandoned { throw DispatchAbandoned() } })

        do {
            _ = try await perform(authorizer)
            XCTFail("Expected DispatchAbandoned")
        } catch is DispatchAbandoned {
            // Expected.
        }
        XCTAssertEqual(transport.requests.count, 1)
        let refreshes = await client.refreshCalls.count
        XCTAssertEqual(refreshes, 0)
        XCTAssertTrue(manager.isAuthenticated)
    }

    func testDispatchValidationFailureDuringRefreshPreventsTheRetry() async throws {
        try await signIn()
        var abandoned = false
        await client.setRefresh { old in
            await MainActor.run { abandoned = true }
            return AuthToken(accessToken: "access-2", refreshToken: old.refreshToken, expiresIn: 3600)
        }
        transport.handler = { _, _ in (401, Data()) }
        let authorizer = makeAuthorizer(validateDispatch: { if abandoned { throw DispatchAbandoned() } })

        do {
            _ = try await perform(authorizer)
            XCTFail("Expected DispatchAbandoned")
        } catch is DispatchAbandoned {
            // Expected.
        }
        XCTAssertEqual(transport.requests.count, 1)
        XCTAssertTrue(manager.isAuthenticated, "The refreshed session is kept; only the request is abandoned")
    }

    // MARK: execute

    func testExecuteReturnsAttemptValueAndRethrowsAttemptErrors() async throws {
        try await signIn()
        let authorizer = makeAuthorizer()
        var seen: [String] = []

        let value: Int = try await authorizer.execute { credential in
            seen.append(credential.accessToken)
            return seen.count == 1 ? .unauthorized : .completed(42)
        }

        XCTAssertEqual(value, 42)
        XCTAssertEqual(seen, ["access-1", "access-2"])

        do {
            let _: Int = try await authorizer.execute { _ in throw DispatchAbandoned() }
            XCTFail("Expected DispatchAbandoned")
        } catch is DispatchAbandoned {
            // Expected.
        }
    }

    func testNonHTTPResponseIsInvalid() async throws {
        try await signIn()
        let authorizer = makeAuthorizer()
        let request = request

        await assertThrows(.invalidResponse) {
            try await authorizer.perform(request) { request in
                (Data(), URLResponse(url: request.url!, mimeType: nil, expectedContentLength: 0, textEncodingName: nil))
            }
        }
    }

    // MARK: Decision table

    func testRecoveryDecisionTable() async throws {
        try await signIn()
        let first = try XCTUnwrap(manager.credentialSnapshot())
        try await manager.refreshToken()
        let refreshed = try XCTUnwrap(manager.credentialSnapshot())
        try await manager.login(credentials: credentials)
        let replaced = try XCTUnwrap(manager.credentialSnapshot())
        await client.setLogin { _ in AuthToken(accessToken: "no-refresh") }
        try await manager.login(credentials: credentials)
        let unrefreshable = try XCTUnwrap(manager.credentialSnapshot())

        func decide(
            _ rejected: AuthCredentialSnapshot, _ current: AuthCredentialSnapshot?,
            retry: Bool = false, replayable: Bool = true, ends: Bool = true
        ) -> UnauthorizedRecovery {
            .decide(rejected: rejected, current: current, isRetry: retry, isReplayable: replayable, endsSession: ends)
        }

        // Current credential rejected.
        XCTAssertEqual(decide(first, first), .refresh)
        XCTAssertEqual(decide(first, first, retry: true), .endSession)
        XCTAssertEqual(decide(first, first, retry: true, ends: false), .giveUp)
        XCTAssertEqual(decide(unrefreshable, unrefreshable), .endSession)
        XCTAssertEqual(decide(unrefreshable, unrefreshable, ends: false), .giveUp)
        // Stale credential rejected.
        XCTAssertEqual(decide(first, refreshed), .retry(with: refreshed))
        XCTAssertEqual(decide(first, refreshed, retry: true), .giveUp)
        XCTAssertEqual(decide(first, replaced), .giveUp)
        XCTAssertEqual(decide(refreshed, replaced), .giveUp)
        // Settling or signed out.
        XCTAssertEqual(decide(first, nil), .giveUp)
        // Output already escaped.
        XCTAssertEqual(decide(first, first, replayable: false), .giveUp)
        XCTAssertEqual(decide(first, refreshed, replayable: false), .giveUp)
    }
}
