import Combine
import XCTest
@testable import AuthKit

@MainActor
final class AuthManagerActorBackedTests: XCTestCase {
    func testCurrentAccessTokenReflectsLoadedState() async throws {
        let storage = TestTokenStorage(
            token: AuthToken(accessToken: "stored-token", refreshToken: "refresh-token", expiresIn: 3600)
        )
        let manager = AuthManager(client: TestAuthClient(), storage: storage)

        await waitUntilAuthenticated(accessToken: "stored-token", manager: manager)

        let accessToken = await manager.currentAccessToken()
        XCTAssertEqual(accessToken, "stored-token")
    }

    func testValidAccessTokenRefreshesExpiredToken() async throws {
        let expiredToken = AuthToken(
            accessToken: "expired-token",
            refreshToken: "refresh-token",
            expiresIn: 10,
            createdAt: Date(timeIntervalSinceNow: -60)
        )
        let client = TestAuthClient()
        let storage = TestTokenStorage(token: expiredToken)
        let manager = AuthManager(client: client, storage: storage)

        await waitUntilAuthenticated(accessToken: "expired-token", manager: manager)

        let accessToken = await manager.validAccessToken()
        XCTAssertEqual(accessToken, "refreshed-token")
        XCTAssertEqual(client.refreshCallCount, 1)
    }

    func testConcurrentExpiredTokenValidationsShareRotatingTokenRefresh() async throws {
        let expiredToken = AuthToken(
            accessToken: "expired-token",
            refreshToken: "refresh-token-1",
            expiresIn: 10,
            createdAt: Date(timeIntervalSinceNow: -60)
        )
        let client = RotatingTokenAuthClient()
        let storage = TestTokenStorage(token: expiredToken)
        let manager = AuthManager(client: client, storage: storage)

        await waitUntilAuthenticated(accessToken: "expired-token", manager: manager)

        let firstValidation = Task { @MainActor in
            try await manager.validateCurrentToken()
        }
        await client.waitUntilFirstRefreshStarts()

        let secondValidationStarted = expectation(description: "Second validation entered AuthManager")
        let secondValidation = Task { @MainActor in
            secondValidationStarted.fulfill()
            return try await manager.validateCurrentToken()
        }
        await fulfillment(of: [secondValidationStarted], timeout: 1)
        await Task.yield()

        let concurrentRefreshCallCount = await client.refreshCallCount
        XCTAssertEqual(concurrentRefreshCallCount, 1)

        await client.releaseFirstRefresh()
        let firstIsValid = try await firstValidation.value
        await client.releaseDuplicateRefresh()
        let secondIsValid = try await secondValidation.value

        XCTAssertTrue(firstIsValid)
        XCTAssertTrue(secondIsValid)

        let storedToken = try await storage.retrieve()
        let finalRefreshCallCount = await client.refreshCallCount
        XCTAssertEqual(manager.currentToken?.accessToken, "refreshed-token")
        XCTAssertEqual(manager.currentToken?.refreshToken, "refresh-token-2")
        XCTAssertEqual(storedToken?.accessToken, "refreshed-token")
        XCTAssertEqual(storedToken?.refreshToken, "refresh-token-2")
        XCTAssertEqual(finalRefreshCallCount, 1)
    }

    func testDelayedInvalidValidationDoesNotDeleteSameAccessTokenRefresh() async throws {
        let token = AuthToken(
            accessToken: "shared-access-token",
            refreshToken: "refresh-token-1",
            expiresIn: 3600
        )
        let client = RotatingTokenAuthClient(
            refreshedAccessToken: "shared-access-token",
            validationResult: false
        )
        let storage = TestTokenStorage(token: token)
        let manager = AuthManager(client: client, storage: storage)

        await waitUntilAuthenticated(accessToken: "shared-access-token", manager: manager)

        let validation = Task { @MainActor in
            try await manager.validateCurrentToken(forceServerValidation: true)
        }
        await client.waitUntilValidationStarts()

        let refresh = Task { @MainActor in
            try await manager.refreshToken()
        }
        await client.waitUntilFirstRefreshStarts()

        await client.releaseValidation()
        await Task.yield()
        await client.releaseFirstRefresh()
        let isValid = try await validation.value
        XCTAssertFalse(isValid)
        try await refresh.value

        let storedToken = try await storage.retrieve()
        XCTAssertEqual(manager.currentToken?.accessToken, "shared-access-token")
        XCTAssertEqual(manager.currentToken?.refreshToken, "refresh-token-2")
        XCTAssertEqual(storedToken?.accessToken, "shared-access-token")
        XCTAssertEqual(storedToken?.refreshToken, "refresh-token-2")
        let refreshCallCount = await client.refreshCallCount
        XCTAssertEqual(refreshCallCount, 1)
    }

    func testDelayedInvalidValidationDoesNotDeleteCommittedSameAccessTokenRefresh() async throws {
        let token = AuthToken(
            accessToken: "shared-access-token",
            refreshToken: "refresh-token-1",
            expiresIn: 3600
        )
        let client = RotatingTokenAuthClient(
            refreshedAccessToken: "shared-access-token",
            validationResult: false
        )
        let storage = TestTokenStorage(token: token)
        let manager = AuthManager(client: client, storage: storage)

        await waitUntilAuthenticated(accessToken: "shared-access-token", manager: manager)

        let validation = Task { @MainActor in
            try await manager.validateCurrentToken(forceServerValidation: true)
        }
        await client.waitUntilValidationStarts()

        let refresh = Task { @MainActor in
            try await manager.refreshToken()
        }
        await client.waitUntilFirstRefreshStarts()
        await client.releaseFirstRefresh()
        try await refresh.value

        await client.releaseValidation()
        let isValid = try await validation.value
        XCTAssertFalse(isValid)

        let storedToken = try await storage.retrieve()
        XCTAssertEqual(manager.currentToken?.accessToken, "shared-access-token")
        XCTAssertEqual(manager.currentToken?.refreshToken, "refresh-token-2")
        XCTAssertEqual(storedToken?.accessToken, "shared-access-token")
        XCTAssertEqual(storedToken?.refreshToken, "refresh-token-2")
    }

    func testDelayedEmailVerificationTokenDoesNotOverwriteRefresh() async throws {
        let token = AuthToken(
            accessToken: "shared-access-token",
            refreshToken: "refresh-token-1",
            expiresIn: 3600
        )
        let client = RotatingTokenAuthClient(
            refreshedAccessToken: "shared-access-token",
            verificationOutcome: .token
        )
        let storage = TestTokenStorage(token: token)
        let manager = AuthManager(client: client, storage: storage)

        await waitUntilAuthenticated(accessToken: "shared-access-token", manager: manager)

        let verification = Task { @MainActor in
            try await manager.verifyEmail(token: "verification-token")
        }
        await client.waitUntilVerificationStarts()

        let refresh = Task { @MainActor in
            try await manager.refreshToken()
        }
        await client.waitUntilFirstRefreshStarts()

        await client.releaseFirstRefresh()
        try await refresh.value
        await client.releaseVerification()
        try await verification.value

        let storedToken = try await storage.retrieve()
        XCTAssertEqual(manager.currentToken?.accessToken, "shared-access-token")
        XCTAssertEqual(manager.currentToken?.refreshToken, "refresh-token-2")
        XCTAssertEqual(storedToken?.accessToken, "shared-access-token")
        XCTAssertEqual(storedToken?.refreshToken, "refresh-token-2")
        XCTAssertFalse(manager.emailVerificationRequired)
    }

    func testDelayedEmailNotVerifiedDoesNotMutateRefresh() async throws {
        let token = AuthToken(
            accessToken: "shared-access-token",
            refreshToken: "refresh-token-1",
            expiresIn: 3600
        )
        let client = RotatingTokenAuthClient(
            refreshedAccessToken: "shared-access-token",
            verificationOutcome: .emailNotVerified
        )
        let storage = TestTokenStorage(token: token)
        let manager = AuthManager(client: client, storage: storage)

        await waitUntilAuthenticated(accessToken: "shared-access-token", manager: manager)

        let refresh = Task { @MainActor in
            try await manager.refreshToken()
        }
        await client.waitUntilFirstRefreshStarts()

        let verification = Task { @MainActor in
            try await manager.verifyEmail(token: "verification-token")
        }
        await client.waitUntilVerificationStarts()

        await client.releaseFirstRefresh()
        try await refresh.value
        await client.releaseVerification()
        do {
            try await verification.value
            XCTFail("Verification should propagate emailNotVerified")
        } catch AuthError.emailNotVerified {
            // Expected.
        } catch {
            XCTFail("Expected emailNotVerified, got \(error)")
        }

        let storedToken = try await storage.retrieve()
        XCTAssertEqual(manager.currentToken?.accessToken, "shared-access-token")
        XCTAssertEqual(manager.currentToken?.refreshToken, "refresh-token-2")
        XCTAssertEqual(storedToken?.refreshToken, "refresh-token-2")
        XCTAssertFalse(manager.emailVerificationRequired)
    }

    func testEmailVerificationTokenDuringInFlightRefreshIsDropped() async throws {
        let token = AuthToken(
            accessToken: "shared-access-token",
            refreshToken: "refresh-token-1",
            expiresIn: 3600
        )
        let client = RotatingTokenAuthClient(
            refreshedAccessToken: "shared-access-token",
            verificationOutcome: .token
        )
        let storage = TestTokenStorage(token: token)
        let manager = AuthManager(client: client, storage: storage)

        await waitUntilAuthenticated(accessToken: "shared-access-token", manager: manager)

        let refresh = Task { @MainActor in
            try await manager.refreshToken()
        }
        await client.waitUntilFirstRefreshStarts()

        let verification = Task { @MainActor in
            try await manager.verifyEmail(token: "verification-token")
        }
        await client.waitUntilVerificationStarts()

        // Release the token-bearing response while the refresh is still in flight.
        await client.releaseVerification()
        try await verification.value

        // The stale response must store no verification token and flip no flag.
        var storedToken = try await storage.retrieve()
        XCTAssertEqual(storedToken?.accessToken, "shared-access-token")
        XCTAssertEqual(storedToken?.refreshToken, "refresh-token-1")
        XCTAssertEqual(manager.currentToken?.accessToken, "shared-access-token")
        XCTAssertEqual(manager.currentToken?.refreshToken, "refresh-token-1")
        XCTAssertFalse(manager.emailVerificationRequired)

        await client.releaseFirstRefresh()
        try await refresh.value

        // The completed refresh preserves its rotated token metadata.
        storedToken = try await storage.retrieve()
        XCTAssertEqual(manager.currentToken?.accessToken, "shared-access-token")
        XCTAssertEqual(manager.currentToken?.refreshToken, "refresh-token-2")
        XCTAssertEqual(storedToken?.accessToken, "shared-access-token")
        XCTAssertEqual(storedToken?.refreshToken, "refresh-token-2")
        XCTAssertFalse(manager.emailVerificationRequired)
        let refreshCallCount = await client.refreshCallCount
        XCTAssertEqual(refreshCallCount, 1)
    }

    func testEmailNotVerifiedDuringInFlightRefreshDoesNotFlagSession() async throws {
        let token = AuthToken(
            accessToken: "shared-access-token",
            refreshToken: "refresh-token-1",
            expiresIn: 3600
        )
        let client = RotatingTokenAuthClient(
            refreshedAccessToken: "shared-access-token",
            verificationOutcome: .emailNotVerified
        )
        let storage = TestTokenStorage(token: token)
        let manager = AuthManager(client: client, storage: storage)

        await waitUntilAuthenticated(accessToken: "shared-access-token", manager: manager)

        let refresh = Task { @MainActor in
            try await manager.refreshToken()
        }
        await client.waitUntilFirstRefreshStarts()

        let verification = Task { @MainActor in
            try await manager.verifyEmail(token: "verification-token")
        }
        await client.waitUntilVerificationStarts()

        // Release emailNotVerified while the refresh is still in flight.
        await client.releaseVerification()
        do {
            try await verification.value
            XCTFail("Verification should propagate emailNotVerified")
        } catch AuthError.emailNotVerified {
            // Expected.
        } catch {
            XCTFail("Expected emailNotVerified, got \(error)")
        }

        // The stale failure must not flag the session for verification.
        XCTAssertFalse(manager.emailVerificationRequired)
        var storedToken = try await storage.retrieve()
        XCTAssertEqual(storedToken?.accessToken, "shared-access-token")
        XCTAssertEqual(storedToken?.refreshToken, "refresh-token-1")

        await client.releaseFirstRefresh()
        try await refresh.value

        storedToken = try await storage.retrieve()
        XCTAssertEqual(manager.currentToken?.accessToken, "shared-access-token")
        XCTAssertEqual(manager.currentToken?.refreshToken, "refresh-token-2")
        XCTAssertEqual(storedToken?.accessToken, "shared-access-token")
        XCTAssertEqual(storedToken?.refreshToken, "refresh-token-2")
        XCTAssertFalse(manager.emailVerificationRequired)
    }

    func testCancelledRefreshWaiterDoesNotCancelSharedRefresh() async throws {
        let expiredToken = AuthToken(
            accessToken: "expired-token",
            refreshToken: "refresh-token-1",
            expiresIn: 10,
            createdAt: Date(timeIntervalSinceNow: -60)
        )
        let client = RotatingTokenAuthClient()
        let storage = TestTokenStorage(token: expiredToken)
        let manager = AuthManager(client: client, storage: storage)

        await waitUntilAuthenticated(accessToken: "expired-token", manager: manager)

        let firstRefresh = Task { @MainActor in
            try await manager.refreshToken()
        }
        await client.waitUntilFirstRefreshStarts()

        let waiterStarted = expectation(description: "Second caller waits for shared refresh")
        let cancelledWaiter = Task { @MainActor in
            waiterStarted.fulfill()
            try await manager.refreshToken()
        }
        await fulfillment(of: [waiterStarted], timeout: 1)
        await Task.yield()
        cancelledWaiter.cancel()

        await client.releaseFirstRefresh()
        try await firstRefresh.value
        do {
            try await cancelledWaiter.value
            XCTFail("Cancelled waiter should throw CancellationError")
        } catch is CancellationError {
            // Expected. Shared refresh work must continue independently.
        } catch {
            XCTFail("Expected CancellationError, got \(error)")
        }

        let refreshCallCount = await client.refreshCallCount
        XCTAssertEqual(refreshCallCount, 1)
        XCTAssertEqual(manager.currentToken?.accessToken, "refreshed-token")
        XCTAssertEqual(manager.currentToken?.refreshToken, "refresh-token-2")
    }

    func testDelayedInvalidValidationDoesNotDeleteNewerLogin() async throws {
        let expiredToken = AuthToken(
            accessToken: "expired-token",
            refreshToken: nil,
            expiresIn: 10,
            createdAt: Date(timeIntervalSinceNow: -60)
        )
        let client = BlockingValidationAuthClient(outcome: .invalid)
        let storage = TestTokenStorage(token: expiredToken)
        let manager = AuthManager(client: client, storage: storage)

        await waitUntilAuthenticated(accessToken: "expired-token", manager: manager)

        let validation = Task { @MainActor in
            try await manager.validateCurrentToken()
        }
        await client.waitUntilValidationStarts()

        try await manager.login(
            credentials: AuthCredentials(username: "new-session", password: "password")
        )
        await client.releaseValidation()

        let isValid = try await validation.value
        let storedToken = try await storage.retrieve()
        XCTAssertFalse(isValid)
        XCTAssertEqual(manager.currentToken?.accessToken, "login-token")
        XCTAssertEqual(storedToken?.accessToken, "login-token")
    }

    func testDelayedThrowingValidationDoesNotDeleteNewerLogin() async throws {
        let expiredToken = AuthToken(
            accessToken: "expired-token",
            refreshToken: nil,
            expiresIn: 10,
            createdAt: Date(timeIntervalSinceNow: -60)
        )
        let client = BlockingValidationAuthClient(outcome: .failure(.unauthorized))
        let storage = TestTokenStorage(token: expiredToken)
        let manager = AuthManager(client: client, storage: storage)

        await waitUntilAuthenticated(accessToken: "expired-token", manager: manager)

        let validation = Task { @MainActor in
            try await manager.validateCurrentToken()
        }
        await client.waitUntilValidationStarts()

        try await manager.login(
            credentials: AuthCredentials(username: "new-session", password: "password")
        )
        await client.releaseValidation()

        let isValid = try await validation.value
        let storedToken = try await storage.retrieve()
        XCTAssertFalse(isValid)
        XCTAssertEqual(manager.currentToken?.accessToken, "login-token")
        XCTAssertEqual(storedToken?.accessToken, "login-token")
    }

    func testDelayedEmailVerificationTokenDoesNotOverwriteNewerLogin() async throws {
        let existingToken = AuthToken(
            accessToken: "existing-token",
            refreshToken: "existing-refresh-token",
            expiresIn: 3600
        )
        let client = BlockingEmailVerificationAuthClient(outcome: .token)
        let storage = TestTokenStorage(token: existingToken)
        let manager = AuthManager(client: client, storage: storage)

        await waitUntilAuthenticated(accessToken: "existing-token", manager: manager)

        let verification = Task { @MainActor in
            try await manager.verifyEmail(token: "verification-token")
        }
        await client.waitUntilVerificationStarts()

        try await manager.login(
            credentials: AuthCredentials(username: "new-session", password: "password")
        )
        await client.releaseVerification()
        try await verification.value

        let storedToken = try await storage.retrieve()
        XCTAssertEqual(manager.currentToken?.accessToken, "login-token")
        XCTAssertEqual(storedToken?.accessToken, "login-token")
        XCTAssertFalse(manager.emailVerificationRequired)
    }

    func testDelayedEmailNotVerifiedErrorDoesNotMutateNewerLogin() async throws {
        let existingToken = AuthToken(
            accessToken: "existing-token",
            refreshToken: "existing-refresh-token",
            expiresIn: 3600
        )
        let client = BlockingEmailVerificationAuthClient(outcome: .emailNotVerified)
        let storage = TestTokenStorage(token: existingToken)
        let manager = AuthManager(client: client, storage: storage)

        await waitUntilAuthenticated(accessToken: "existing-token", manager: manager)

        let verification = Task { @MainActor in
            try await manager.verifyEmail(token: "verification-token")
        }
        await client.waitUntilVerificationStarts()

        try await manager.login(
            credentials: AuthCredentials(username: "new-session", password: "password")
        )
        await client.releaseVerification()

        do {
            try await verification.value
            XCTFail("Verification should propagate emailNotVerified")
        } catch AuthError.emailNotVerified {
            // Expected.
        } catch {
            XCTFail("Expected emailNotVerified, got \(error)")
        }

        let storedToken = try await storage.retrieve()
        XCTAssertEqual(manager.currentToken?.accessToken, "login-token")
        XCTAssertEqual(storedToken?.accessToken, "login-token")
        XCTAssertFalse(manager.emailVerificationRequired)
    }

    func testConcurrentRefreshFailurePropagatesToAllWaiters() async throws {
        let expiredToken = AuthToken(
            accessToken: "expired-token",
            refreshToken: "refresh-token-1",
            expiresIn: 10,
            createdAt: Date(timeIntervalSinceNow: -60)
        )
        let client = RotatingTokenAuthClient(shouldFailFirstRefresh: true)
        let storage = TestTokenStorage(token: expiredToken, shouldFailDeletion: true)
        let manager = AuthManager(client: client, storage: storage)

        await waitUntilAuthenticated(accessToken: "expired-token", manager: manager)

        let firstRefresh = Task { @MainActor in
            try await manager.refreshToken()
        }
        await client.waitUntilFirstRefreshStarts()

        let secondRefreshStarted = expectation(description: "Second refresh entered AuthManager")
        let secondRefresh = Task { @MainActor in
            secondRefreshStarted.fulfill()
            try await manager.refreshToken()
        }
        await fulfillment(of: [secondRefreshStarted], timeout: 1)
        await Task.yield()

        let concurrentRefreshCallCount = await client.refreshCallCount
        XCTAssertEqual(concurrentRefreshCallCount, 1)
        await client.releaseFirstRefresh()

        do {
            try await firstRefresh.value
            XCTFail("First refresh should propagate unauthorized")
        } catch AuthError.unauthorized {
            // Expected.
        } catch {
            XCTFail("Expected unauthorized, got \(error)")
        }

        do {
            try await secondRefresh.value
            XCTFail("Second refresh should propagate unauthorized")
        } catch AuthError.unauthorized {
            // Expected.
        } catch {
            XCTFail("Expected unauthorized, got \(error)")
        }

        let storedToken = try await storage.retrieve()
        XCTAssertFalse(manager.isAuthenticated)
        XCTAssertEqual(storedToken?.accessToken, "expired-token")
    }

    func testRemoteLogoutFailureStillClearsLocalAuthenticationAndPropagatesError() async throws {
        let token = AuthToken(accessToken: "stored-token", refreshToken: "refresh-token-1", expiresIn: 3600)
        let client = TestAuthClient(shouldFailLogout: true)
        let storage = TestTokenStorage(token: token)
        let manager = AuthManager(client: client, storage: storage)

        await waitUntilAuthenticated(accessToken: "stored-token", manager: manager)

        do {
            try await manager.logout()
            XCTFail("Remote logout failure should be propagated")
        } catch AuthError.unauthorized {
            // Expected.
        } catch {
            XCTFail("Expected unauthorized, got \(error)")
        }

        let storedToken = try await storage.retrieve()
        let currentAccessToken = await manager.currentAccessToken()
        XCTAssertEqual(client.logoutToken?.accessToken, "stored-token")
        XCTAssertNil(storedToken)
        XCTAssertFalse(manager.isAuthenticated)
        XCTAssertNil(manager.currentToken)
        XCTAssertNil(currentAccessToken)
    }

    @available(*, deprecated, message: "Exercises the deprecated token-only conditional logout")
    func testConditionalLogoutCannotRevokeANewerToken() async throws {
        let token = AuthToken(accessToken: "new-session", refreshToken: "new-refresh", expiresIn: 3600)
        let client = TestAuthClient()
        let storage = TestTokenStorage(token: token)
        let manager = AuthManager(client: client, storage: storage)
        await waitUntilAuthenticated(accessToken: "new-session", manager: manager)

        let didLogoutOldSession = try await manager.logout(ifCurrentAccessTokenMatches: "old-session")
        XCTAssertFalse(didLogoutOldSession)
        XCTAssertEqual(manager.currentToken?.accessToken, "new-session")
        let storedToken = try await storage.retrieve()
        XCTAssertEqual(storedToken?.accessToken, "new-session")
        XCTAssertNil(client.logoutToken)

        let didLogoutCurrentSession = try await manager.logout(ifCurrentAccessTokenMatches: "new-session")
        XCTAssertTrue(didLogoutCurrentSession)
        XCTAssertFalse(manager.isAuthenticated)
        let deletedToken = try await storage.retrieve()
        XCTAssertNil(deletedToken)
    }

    func testCancelledQueuedTransitionDoesNotMutateStateOrBlockNextTransition() async throws {
        let token = AuthToken(accessToken: "stored-token", refreshToken: "refresh-token-1", expiresIn: 3600)
        let client = RotatingTokenAuthClient(shouldBlockLogout: true)
        let storage = TestTokenStorage(token: token)
        let manager = AuthManager(client: client, storage: storage)

        await waitUntilAuthenticated(accessToken: "stored-token", manager: manager)

        let logout = Task { @MainActor in
            try await manager.logout()
        }
        await client.waitUntilLogoutStarts()

        let queuedLoginStarted = expectation(description: "Login queued behind logout")
        let queuedLogin = Task { @MainActor in
            queuedLoginStarted.fulfill()
            try await manager.login(
                credentials: AuthCredentials(username: "cancelled", password: "password")
            )
        }
        await fulfillment(of: [queuedLoginStarted], timeout: 1)
        await Task.yield()
        queuedLogin.cancel()

        await client.releaseLogout()
        try await logout.value

        do {
            try await queuedLogin.value
            XCTFail("Cancelled queued login should not run")
        } catch is CancellationError {
            // Expected.
        } catch {
            XCTFail("Expected CancellationError, got \(error)")
        }

        XCTAssertFalse(manager.isAuthenticated)
        try await manager.login(
            credentials: AuthCredentials(username: "next", password: "password")
        )
        XCTAssertEqual(manager.currentToken?.accessToken, "login-token")
    }

    func testLogoutDuringRefreshDoesNotRestoreAuthentication() async throws {
        let expiredToken = AuthToken(
            accessToken: "expired-token",
            refreshToken: "refresh-token-1",
            expiresIn: 10,
            createdAt: Date(timeIntervalSinceNow: -60)
        )
        let client = RotatingTokenAuthClient()
        let storage = TestTokenStorage(token: expiredToken)
        let manager = AuthManager(client: client, storage: storage)

        await waitUntilAuthenticated(accessToken: "expired-token", manager: manager)

        let refresh = Task { @MainActor in
            try await manager.refreshToken()
        }
        await client.waitUntilFirstRefreshStarts()

        let logout = Task { @MainActor in
            try await manager.logout()
        }
        await client.waitUntilFirstRefreshCancellation()
        await client.releaseFirstRefresh()

        do {
            try await refresh.value
            XCTFail("Invalidated refresh should not restore authentication")
        } catch AuthError.noToken {
            // Expected when logout invalidates the in-flight refresh.
        } catch {
            XCTFail("Expected noToken, got \(error)")
        }
        try await logout.value

        let storedToken = try await storage.retrieve()
        let logoutToken = await client.logoutToken
        XCTAssertFalse(manager.isAuthenticated)
        XCTAssertNil(storedToken)
        XCTAssertEqual(logoutToken?.accessToken, "expired-token")
    }

    private func waitUntilAuthenticated(accessToken: String, manager: AuthManager) async {
        guard manager.currentToken?.accessToken != accessToken else { return }

        let tokenLoaded = expectation(description: "AuthManager loaded \(accessToken)")
        let cancellable = manager.$authState
            .first { state in
                guard case .authenticated(let token) = state else { return false }
                return token.accessToken == accessToken
            }
            .sink { _ in tokenLoaded.fulfill() }

        await fulfillment(of: [tokenLoaded], timeout: 1)
        withExtendedLifetime(cancellable) {}
    }
}

private enum TestStorageError: Error {
    case deleteFailed
}

private final class TestTokenStorage: TokenStorage {
    private var token: AuthToken?
    private let shouldFailDeletion: Bool

    init(token: AuthToken? = nil, shouldFailDeletion: Bool = false) {
        self.token = token
        self.shouldFailDeletion = shouldFailDeletion
    }

    func store(_ token: AuthToken) async throws {
        self.token = token
    }

    func retrieve() async throws -> AuthToken? {
        token
    }

    func delete() async throws {
        guard !shouldFailDeletion else {
            throw TestStorageError.deleteFailed
        }
        token = nil
    }
}

private actor BlockingValidationAuthClient: AuthClientProtocol {
    enum Outcome {
        case invalid
        case failure(AuthError)
    }

    private let outcome: Outcome
    private var validationContinuation: CheckedContinuation<Void, Never>?
    private var validationStarted = false
    private var validationReleased = false
    private var validationWaiters: [CheckedContinuation<Void, Never>] = []

    init(outcome: Outcome) {
        self.outcome = outcome
    }

    func waitUntilValidationStarts() async {
        guard !validationStarted else { return }

        await withCheckedContinuation { continuation in
            validationWaiters.append(continuation)
        }
    }

    func releaseValidation() {
        validationReleased = true
        validationContinuation?.resume()
        validationContinuation = nil
    }

    func login(credentials: AuthCredentials) async throws -> AuthToken {
        AuthToken(accessToken: "login-token", refreshToken: "login-refresh-token", expiresIn: 3600)
    }

    func register(registration: AuthRegistration) async throws -> AuthToken {
        AuthToken(accessToken: "register-token", refreshToken: "register-refresh-token", expiresIn: 3600)
    }

    func refreshToken(_ token: AuthToken) async throws -> AuthToken {
        AuthToken(accessToken: "refreshed-token", refreshToken: token.refreshToken, expiresIn: 3600)
    }

    func logout(token: AuthToken) async throws {}

    func validateToken(_ token: AuthToken) async throws -> Bool {
        validationStarted = true
        validationWaiters.forEach { $0.resume() }
        validationWaiters.removeAll()

        if !validationReleased {
            await withCheckedContinuation { continuation in
                validationContinuation = continuation
            }
        }

        switch outcome {
        case .invalid:
            return false
        case .failure(let error):
            throw error
        }
    }

    func getProfile(token: AuthToken) async throws -> UserProfile {
        UserProfile(id: 1, username: "test", email: "test@example.com", isAdmin: false, createdAt: nil)
    }

    func listUsers(token: AuthToken) async throws -> [UserProfile] { [] }

    func verifyEmail(token: String) async throws -> VerifyEmailResponse {
        VerifyEmailResponse(success: true, message: "ok", token: nil, userId: nil)
    }

    func resendVerificationEmail(email: String) async throws -> ResendVerificationResponse {
        ResendVerificationResponse(success: true, message: "ok")
    }

    func forgotPassword(email: String) async throws -> ForgotPasswordResponse {
        ForgotPasswordResponse(success: true, message: "ok")
    }

    func resetPassword(token: String, newPassword: String) async throws -> ResetPasswordResponse {
        ResetPasswordResponse(success: true, message: "ok")
    }

    func changePassword(token: AuthToken, currentPassword: String, newPassword: String) async throws -> ChangePasswordResponse {
        ChangePasswordResponse(success: true, message: "ok")
    }
}

private actor BlockingEmailVerificationAuthClient: AuthClientProtocol {
    enum Outcome {
        case token
        case emailNotVerified
    }

    private let outcome: Outcome
    private var verificationContinuation: CheckedContinuation<Void, Never>?
    private var verificationStarted = false
    private var verificationReleased = false
    private var verificationWaiters: [CheckedContinuation<Void, Never>] = []

    init(outcome: Outcome) {
        self.outcome = outcome
    }

    func waitUntilVerificationStarts() async {
        guard !verificationStarted else { return }

        await withCheckedContinuation { continuation in
            verificationWaiters.append(continuation)
        }
    }

    func releaseVerification() {
        verificationReleased = true
        verificationContinuation?.resume()
        verificationContinuation = nil
    }

    func login(credentials: AuthCredentials) async throws -> AuthToken {
        AuthToken(accessToken: "login-token", refreshToken: "login-refresh-token", expiresIn: 3600)
    }

    func register(registration: AuthRegistration) async throws -> AuthToken {
        AuthToken(accessToken: "register-token", refreshToken: "register-refresh-token", expiresIn: 3600)
    }

    func refreshToken(_ token: AuthToken) async throws -> AuthToken {
        AuthToken(accessToken: "refreshed-token", refreshToken: token.refreshToken, expiresIn: 3600)
    }

    func logout(token: AuthToken) async throws {}

    func validateToken(_ token: AuthToken) async throws -> Bool { true }

    func getProfile(token: AuthToken) async throws -> UserProfile {
        UserProfile(id: 1, username: "test", email: "test@example.com", isAdmin: false, createdAt: nil)
    }

    func listUsers(token: AuthToken) async throws -> [UserProfile] { [] }

    func verifyEmail(token: String) async throws -> VerifyEmailResponse {
        verificationStarted = true
        verificationWaiters.forEach { $0.resume() }
        verificationWaiters.removeAll()

        if !verificationReleased {
            await withCheckedContinuation { continuation in
                verificationContinuation = continuation
            }
        }

        switch outcome {
        case .token:
            return VerifyEmailResponse(
                success: true,
                message: "verified",
                token: "verified-token",
                userId: 1
            )
        case .emailNotVerified:
            throw AuthError.emailNotVerified
        }
    }

    func resendVerificationEmail(email: String) async throws -> ResendVerificationResponse {
        ResendVerificationResponse(success: true, message: "ok")
    }

    func forgotPassword(email: String) async throws -> ForgotPasswordResponse {
        ForgotPasswordResponse(success: true, message: "ok")
    }

    func resetPassword(token: String, newPassword: String) async throws -> ResetPasswordResponse {
        ResetPasswordResponse(success: true, message: "ok")
    }

    func changePassword(token: AuthToken, currentPassword: String, newPassword: String) async throws -> ChangePasswordResponse {
        ChangePasswordResponse(success: true, message: "ok")
    }
}

private actor RotatingTokenAuthClient: AuthClientProtocol {
    enum VerificationOutcome {
        case token
        case emailNotVerified
    }

    private(set) var refreshCallCount = 0
    private(set) var logoutToken: AuthToken?
    private let shouldFailFirstRefresh: Bool
    private let shouldBlockLogout: Bool
    private let refreshedAccessToken: String
    private let validationResult: Bool?
    private let verificationOutcome: VerificationOutcome?
    private var firstRefreshContinuation: CheckedContinuation<Void, Never>?
    private var duplicateRefreshContinuation: CheckedContinuation<Void, Never>?
    private var firstRefreshStarted = false
    private var firstRefreshReleased = false
    private var firstRefreshCancellationObserved = false
    private var duplicateRefreshReleased = false
    private var firstRefreshWaiters: [CheckedContinuation<Void, Never>] = []
    private var firstRefreshCancellationWaiters: [CheckedContinuation<Void, Never>] = []
    private var logoutContinuation: CheckedContinuation<Void, Never>?
    private var logoutStarted = false
    private var logoutReleased = false
    private var logoutWaiters: [CheckedContinuation<Void, Never>] = []
    private var validationContinuation: CheckedContinuation<Void, Never>?
    private var validationStarted = false
    private var validationReleased = false
    private var validationWaiters: [CheckedContinuation<Void, Never>] = []
    private var verificationContinuation: CheckedContinuation<Void, Never>?
    private var verificationStarted = false
    private var verificationReleased = false
    private var verificationWaiters: [CheckedContinuation<Void, Never>] = []

    init(
        shouldFailFirstRefresh: Bool = false,
        shouldBlockLogout: Bool = false,
        refreshedAccessToken: String = "refreshed-token",
        validationResult: Bool? = nil,
        verificationOutcome: VerificationOutcome? = nil
    ) {
        self.shouldFailFirstRefresh = shouldFailFirstRefresh
        self.shouldBlockLogout = shouldBlockLogout
        self.refreshedAccessToken = refreshedAccessToken
        self.validationResult = validationResult
        self.verificationOutcome = verificationOutcome
    }

    func waitUntilFirstRefreshStarts() async {
        guard !firstRefreshStarted else { return }

        await withCheckedContinuation { continuation in
            firstRefreshWaiters.append(continuation)
        }
    }

    func waitUntilFirstRefreshCancellation() async {
        guard !firstRefreshCancellationObserved else { return }

        await withCheckedContinuation { continuation in
            firstRefreshCancellationWaiters.append(continuation)
        }
    }

    func releaseFirstRefresh() {
        firstRefreshReleased = true
        firstRefreshContinuation?.resume()
        firstRefreshContinuation = nil
    }

    func releaseDuplicateRefresh() {
        duplicateRefreshReleased = true
        duplicateRefreshContinuation?.resume()
        duplicateRefreshContinuation = nil
    }

    func waitUntilValidationStarts() async {
        guard !validationStarted else { return }

        await withCheckedContinuation { continuation in
            validationWaiters.append(continuation)
        }
    }

    func releaseValidation() {
        validationReleased = true
        validationContinuation?.resume()
        validationContinuation = nil
    }

    func waitUntilVerificationStarts() async {
        guard !verificationStarted else { return }

        await withCheckedContinuation { continuation in
            verificationWaiters.append(continuation)
        }
    }

    func releaseVerification() {
        verificationReleased = true
        verificationContinuation?.resume()
        verificationContinuation = nil
    }

    func waitUntilLogoutStarts() async {
        guard !logoutStarted else { return }

        await withCheckedContinuation { continuation in
            logoutWaiters.append(continuation)
        }
    }

    func releaseLogout() {
        logoutReleased = true
        logoutContinuation?.resume()
        logoutContinuation = nil
    }

    func login(credentials: AuthCredentials) async throws -> AuthToken {
        AuthToken(accessToken: "login-token", refreshToken: "refresh-token-1", expiresIn: 3600)
    }

    func register(registration: AuthRegistration) async throws -> AuthToken {
        AuthToken(accessToken: "register-token", refreshToken: "refresh-token-1", expiresIn: 3600)
    }

    func refreshToken(_ token: AuthToken) async throws -> AuthToken {
        refreshCallCount += 1

        guard refreshCallCount == 1 else {
            if !duplicateRefreshReleased {
                await withCheckedContinuation { continuation in
                    duplicateRefreshContinuation = continuation
                }
            }
            throw AuthError.unauthorized
        }

        firstRefreshStarted = true
        firstRefreshWaiters.forEach { $0.resume() }
        firstRefreshWaiters.removeAll()

        if !firstRefreshReleased {
            await withTaskCancellationHandler {
                await withCheckedContinuation { continuation in
                    firstRefreshContinuation = continuation
                }
            } onCancel: {
                Task {
                    await self.recordFirstRefreshCancellation()
                }
            }
        }

        guard token.refreshToken == "refresh-token-1", !shouldFailFirstRefresh else {
            throw AuthError.unauthorized
        }

        return AuthToken(
            accessToken: refreshedAccessToken,
            refreshToken: "refresh-token-2",
            expiresIn: 3600
        )
    }

    private func recordFirstRefreshCancellation() {
        firstRefreshCancellationObserved = true
        firstRefreshCancellationWaiters.forEach { $0.resume() }
        firstRefreshCancellationWaiters.removeAll()
    }

    func logout(token: AuthToken) async throws {
        logoutToken = token
        logoutStarted = true
        logoutWaiters.forEach { $0.resume() }
        logoutWaiters.removeAll()

        if shouldBlockLogout && !logoutReleased {
            await withCheckedContinuation { continuation in
                logoutContinuation = continuation
            }
        }
    }

    func validateToken(_ token: AuthToken) async throws -> Bool {
        guard let validationResult else { return true }

        validationStarted = true
        validationWaiters.forEach { $0.resume() }
        validationWaiters.removeAll()

        if !validationReleased {
            await withCheckedContinuation { continuation in
                validationContinuation = continuation
            }
        }

        return validationResult
    }

    func getProfile(token: AuthToken) async throws -> UserProfile {
        UserProfile(id: 1, username: "test", email: "test@example.com", isAdmin: false, createdAt: nil)
    }

    func listUsers(token: AuthToken) async throws -> [UserProfile] { [] }

    func verifyEmail(token: String) async throws -> VerifyEmailResponse {
        guard let verificationOutcome else {
            return VerifyEmailResponse(success: true, message: "ok", token: nil, userId: nil)
        }

        verificationStarted = true
        verificationWaiters.forEach { $0.resume() }
        verificationWaiters.removeAll()

        if !verificationReleased {
            await withCheckedContinuation { continuation in
                verificationContinuation = continuation
            }
        }

        switch verificationOutcome {
        case .token:
            return VerifyEmailResponse(
                success: true,
                message: "verified",
                token: "verified-token",
                userId: 1
            )
        case .emailNotVerified:
            throw AuthError.emailNotVerified
        }
    }

    func resendVerificationEmail(email: String) async throws -> ResendVerificationResponse {
        ResendVerificationResponse(success: true, message: "ok")
    }

    func forgotPassword(email: String) async throws -> ForgotPasswordResponse {
        ForgotPasswordResponse(success: true, message: "ok")
    }

    func resetPassword(token: String, newPassword: String) async throws -> ResetPasswordResponse {
        ResetPasswordResponse(success: true, message: "ok")
    }

    func changePassword(token: AuthToken, currentPassword: String, newPassword: String) async throws -> ChangePasswordResponse {
        ChangePasswordResponse(success: true, message: "ok")
    }
}

private final class TestAuthClient: AuthClientProtocol {
    var refreshCallCount = 0
    private(set) var logoutToken: AuthToken?
    private let shouldFailLogout: Bool

    init(shouldFailLogout: Bool = false) {
        self.shouldFailLogout = shouldFailLogout
    }

    func login(credentials: AuthCredentials) async throws -> AuthToken {
        AuthToken(accessToken: "login-token", refreshToken: "refresh-token", expiresIn: 3600)
    }

    func register(registration: AuthRegistration) async throws -> AuthToken {
        AuthToken(accessToken: "register-token", refreshToken: "refresh-token", expiresIn: 3600)
    }

    func refreshToken(_ token: AuthToken) async throws -> AuthToken {
        refreshCallCount += 1
        return AuthToken(accessToken: "refreshed-token", refreshToken: token.refreshToken, expiresIn: 3600)
    }

    func logout(token: AuthToken) async throws {
        logoutToken = token
        if shouldFailLogout {
            throw AuthError.unauthorized
        }
    }

    func validateToken(_ token: AuthToken) async throws -> Bool { true }

    func getProfile(token: AuthToken) async throws -> UserProfile {
        UserProfile(id: 1, username: "test", email: "test@example.com", isAdmin: false, createdAt: nil)
    }

    func listUsers(token: AuthToken) async throws -> [UserProfile] { [] }

    func verifyEmail(token: String) async throws -> VerifyEmailResponse {
        VerifyEmailResponse(success: true, message: "ok", token: nil, userId: nil)
    }

    func resendVerificationEmail(email: String) async throws -> ResendVerificationResponse {
        ResendVerificationResponse(success: true, message: "ok")
    }

    func forgotPassword(email: String) async throws -> ForgotPasswordResponse {
        ForgotPasswordResponse(success: true, message: "ok")
    }

    func resetPassword(token: String, newPassword: String) async throws -> ResetPasswordResponse {
        ResetPasswordResponse(success: true, message: "ok")
    }

    func changePassword(token: AuthToken, currentPassword: String, newPassword: String) async throws -> ChangePasswordResponse {
        ChangePasswordResponse(success: true, message: "ok")
    }
}
