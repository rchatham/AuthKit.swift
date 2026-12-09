import XCTest
@testable import AuthKit

/// Every dependency is explicit memory state, including AuthManager's initial load.
/// No AuthClient, URLSession, KeychainTokenStorage or persistent defaults are used.
@available(*, deprecated, message: "Exercises the deprecated token-only conditional refresh")
@MainActor
final class AuthManagerConditionalRefreshTests: XCTestCase {
    func testStaleRejectedTokenDoesNotRefreshOrDeleteReplacement() async throws {
        let client = MockConditionalRefreshClient(failsRefresh: true)
        let storage = MockConditionalRefreshStorage()
        let manager = try await makeManager(client: client, storage: storage)
        try await login("session-a", manager: manager)
        try await login("session-b", manager: manager)

        let refreshed = try await manager.refreshToken(ifCurrentAccessTokenMatches: "session-a")

        XCTAssertFalse(refreshed)
        await assertSession("session-b", manager: manager, storage: storage)
        let refreshes = await client.refreshes
        let logouts = await client.logouts
        XCTAssertTrue(refreshes.isEmpty)
        XCTAssertEqual(logouts, 0)
    }

    func testMatchingRejectedTokenRefreshes() async throws {
        let client = MockConditionalRefreshClient()
        let storage = MockConditionalRefreshStorage()
        let manager = try await makeManager(client: client, storage: storage)
        try await login("session-a", manager: manager)

        let refreshed = try await manager.refreshToken(ifCurrentAccessTokenMatches: "session-a")

        XCTAssertTrue(refreshed)
        await assertSession("refreshed-session-a", manager: manager, storage: storage)
        let refreshes = await client.refreshes
        XCTAssertEqual(refreshes, ["session-a"])
    }

    func testMatchingRefreshFailureStillClearsRejectedSession() async throws {
        let client = MockConditionalRefreshClient(failsRefresh: true)
        let storage = MockConditionalRefreshStorage()
        let manager = try await makeManager(client: client, storage: storage)
        try await login("session-a", manager: manager)

        do {
            _ = try await manager.refreshToken(ifCurrentAccessTokenMatches: "session-a")
            XCTFail("A matching refresh failure must throw, not report a stale no-op")
        } catch AuthError.noToken {
            // Expected synthetic client failure.
        }

        let stored = try await storage.retrieve()
        let deletions = await storage.deletions
        let refreshes = await client.refreshes
        XCTAssertNil(manager.currentToken)
        XCTAssertNil(stored)
        XCTAssertEqual(deletions, 1)
        XCTAssertEqual(refreshes, ["session-a"])
    }

    func testMatchingConcurrentCallsShareSingleRefresh() async throws {
        let client = MockConditionalRefreshClient(pausesRefresh: true)
        let storage = MockConditionalRefreshStorage()
        let manager = try await makeManager(client: client, storage: storage)
        try await login("session-a", manager: manager)
        let first = Task { try await manager.refreshToken(ifCurrentAccessTokenMatches: "session-a") }
        defer { first.cancel() }
        try await waitUntilRefreshStarted(client: client)
        let secondEntered = expectation(description: "Second matching caller entered the manager")
        let second = Task { @MainActor in
            secondEntered.fulfill()
            return try await manager.refreshToken(ifCurrentAccessTokenMatches: "session-a")
        }
        defer { second.cancel() }
        await fulfillment(of: [secondEntered], timeout: 1)
        await client.releaseRefresh()
        let firstResult = try await first.value
        let secondResult = try await second.value

        XCTAssertTrue(firstResult)
        XCTAssertTrue(secondResult)
        let refreshes = await client.refreshes
        XCTAssertEqual(refreshes, ["session-a"])
        await assertSession("refreshed-session-a", manager: manager, storage: storage)
    }

    func testStaleCallDoesNotJoinReplacementRefresh() async throws {
        let client = MockConditionalRefreshClient(pausesRefresh: true)
        let storage = MockConditionalRefreshStorage()
        let manager = try await makeManager(client: client, storage: storage)
        try await login("session-b", manager: manager)
        let replacementRefresh = Task { try await manager.refreshToken(ifCurrentAccessTokenMatches: "session-b") }
        defer { replacementRefresh.cancel() }
        try await waitUntilRefreshStarted(client: client)

        // Must return before B's refresh is released, rather than join that task.
        let staleResult = try await manager.refreshToken(ifCurrentAccessTokenMatches: "session-a")
        XCTAssertFalse(staleResult)
        await client.releaseRefresh()
        let replacementResult = try await replacementRefresh.value
        XCTAssertTrue(replacementResult)
        let refreshes = await client.refreshes
        XCTAssertEqual(refreshes, ["session-b"])
        await assertSession("refreshed-session-b", manager: manager, storage: storage)
    }

    func testUnconditionalRefreshStillSharesConditionalOperation() async throws {
        let client = MockConditionalRefreshClient(pausesRefresh: true)
        let storage = MockConditionalRefreshStorage()
        let manager = try await makeManager(client: client, storage: storage)
        try await login("session-a", manager: manager)
        let conditional = Task { try await manager.refreshToken(ifCurrentAccessTokenMatches: "session-a") }
        defer { conditional.cancel() }
        try await waitUntilRefreshStarted(client: client)
        let unconditionalEntered = expectation(description: "Legacy caller entered the manager")
        let unconditional = Task { @MainActor in
            unconditionalEntered.fulfill()
            try await manager.refreshToken()
        }
        defer { unconditional.cancel() }
        await fulfillment(of: [unconditionalEntered], timeout: 1)
        await client.releaseRefresh()
        let conditionalResult = try await conditional.value
        try await unconditional.value

        XCTAssertTrue(conditionalResult)
        let refreshes = await client.refreshes
        XCTAssertEqual(refreshes, ["session-a"])
        await assertSession("refreshed-session-a", manager: manager, storage: storage)
    }

    private func makeManager(
        client: MockConditionalRefreshClient,
        storage: MockConditionalRefreshStorage
    ) async throws -> AuthManager {
        addTeardownBlock { await client.releaseRefresh() }
        let manager = AuthManager(client: client, storage: storage)
        let initialRetrieval = await storage.initialRetrieval
        await fulfillment(of: [initialRetrieval], timeout: 1)
        guard await storage.didRetrieve else {
            throw MockConditionalRefreshSynchronizationError.initialLoadDidNotStart
        }
        // retrieve() is reached only after initial load acquires its transition
        // lock. The subsequent login queues behind that load if necessary, so
        // login's return cannot leave an unstarted initial-load task behind it.
        return manager
    }

    private func waitUntilRefreshStarted(client: MockConditionalRefreshClient) async throws {
        let refreshStarted = await client.refreshStarted
        await fulfillment(of: [refreshStarted], timeout: 1)
        let refreshes = await client.refreshes
        guard !refreshes.isEmpty else {
            throw MockConditionalRefreshSynchronizationError.refreshDidNotStart
        }
    }

    private func login(_ name: String, manager: AuthManager) async throws {
        try await manager.login(credentials: AuthCredentials(username: name, password: "memory-only"))
    }

    private func assertSession(_ token: String, manager: AuthManager, storage: MockConditionalRefreshStorage) async {
        let stored = await storage.storedToken
        let deletions = await storage.deletions
        XCTAssertEqual(manager.currentToken?.accessToken, token)
        XCTAssertEqual(stored?.accessToken, token)
        XCTAssertEqual(deletions, 0)
    }
}

private enum MockConditionalRefreshSynchronizationError: Error {
    case initialLoadDidNotStart
    case refreshDidNotStart
}

private actor MockConditionalRefreshStorage: TokenStorage {
    let initialRetrieval = XCTestExpectation(description: "Initial memory token load reached storage")
    private(set) var didRetrieve = false
    private(set) var storedToken: AuthToken?
    private(set) var deletions = 0

    func store(_ token: AuthToken) async throws { storedToken = token }
    func retrieve() async throws -> AuthToken? {
        if !didRetrieve {
            didRetrieve = true
            initialRetrieval.fulfill()
        }
        return storedToken
    }
    func delete() async throws {
        deletions += 1
        storedToken = nil
    }
}

private actor MockConditionalRefreshClient: AuthClientProtocol {
    private let failsRefresh: Bool
    private let pausesRefresh: Bool
    private(set) var refreshes: [String] = []
    private(set) var logouts = 0
    let refreshStarted = XCTestExpectation(description: "Memory client refresh started")
    private var refreshContinuations: [CheckedContinuation<Void, Never>] = []
    private var refreshReleased = false

    init(failsRefresh: Bool = false, pausesRefresh: Bool = false) {
        self.failsRefresh = failsRefresh
        self.pausesRefresh = pausesRefresh
    }

    func releaseRefresh() {
        // Latch release for teardown/early failure and any unexpected duplicate
        // calls, without losing or overwriting a suspended caller's continuation.
        refreshReleased = true
        let continuations = refreshContinuations
        refreshContinuations.removeAll()
        continuations.forEach { $0.resume() }
    }

    func login(credentials: AuthCredentials) async throws -> AuthToken {
        AuthToken(accessToken: credentials.username, refreshToken: "memory-refresh", expiresIn: 3600)
    }

    func refreshToken(_ token: AuthToken) async throws -> AuthToken {
        refreshes.append(token.accessToken)
        if refreshes.count == 1 {
            refreshStarted.fulfill()
        }
        if pausesRefresh && !refreshReleased {
            await withCheckedContinuation { continuation in
                refreshContinuations.append(continuation)
            }
        }
        guard !failsRefresh else { throw AuthError.noToken }
        return AuthToken(accessToken: "refreshed-\(token.accessToken)", refreshToken: "rotated-memory-refresh", expiresIn: 3600)
    }

    func logout(token: AuthToken) async throws { logouts += 1 }
    func validateToken(_ token: AuthToken) async throws -> Bool { true }
    func register(registration: AuthRegistration) async throws -> AuthToken { throw AuthError.noToken }
    func getProfile(token: AuthToken) async throws -> UserProfile { throw AuthError.noToken }
    func listUsers(token: AuthToken) async throws -> [UserProfile] { throw AuthError.noToken }
    func verifyEmail(token: String) async throws -> VerifyEmailResponse { throw AuthError.noToken }
    func resendVerificationEmail(email: String) async throws -> ResendVerificationResponse { throw AuthError.noToken }
    func forgotPassword(email: String) async throws -> ForgotPasswordResponse { throw AuthError.noToken }
    func resetPassword(token: String, newPassword: String) async throws -> ResetPasswordResponse { throw AuthError.noToken }
    func changePassword(token: AuthToken, currentPassword: String, newPassword: String) async throws -> ChangePasswordResponse { throw AuthError.noToken }
}
