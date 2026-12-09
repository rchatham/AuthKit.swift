import Combine
import Foundation
import XCTest
@testable import AuthKit

@MainActor
final class AuthManagerSessionIdentityTests: XCTestCase {
    private func fixture(stored: AuthToken? = nil) async -> IdentityFixture {
        let fixture = IdentityFixture(stored: stored)
        addTeardownBlock { await fixture.cleanup() }
        await fixture.manager.waitForInitialTokenLoad()
        return fixture
    }

    func testSameBearerReplacementRejectsOldSnapshotAfterPublication() async throws {
        let f = await fixture()
        let a = try await f.login()
        let b = try await f.login()
        XCTAssertEqual(a.accessToken, b.accessToken)
        XCTAssertNotEqual(a.sessionIdentity, b.sessionIdentity)
        guard case .stale = try await f.manager.refreshToken(ifCurrentCredentialMatches: a) else {
            return XCTFail("Old lineage must not refresh B")
        }
        guard case .stale = try await f.manager.logout(ifCurrentCredentialMatches: a) else {
            return XCTFail("Old lineage must not delete B")
        }
        let refreshes = await f.client.refreshes
        let deletes = await f.storage.deletes
        XCTAssertEqual(refreshes, 0)
        XCTAssertEqual(deletes, 0)
        XCTAssertEqual(f.manager.credentialSnapshot()?.sessionIdentity, b.sessionIdentity)
    }

    func testQueuedLogoutBehindReplacementCancelJoinRejectsSameBearerB() async throws {
        let f = await fixture()
        let a = try await f.login()
        let gate = f.gate()
        await f.client.setRefreshGate(gate)
        let refresh = f.spawn { try await f.manager.refreshToken(ifCurrentCredentialMatches: a) }
        try await f.wait(gate)
        let replacement = f.spawn { try await f.manager.login(credentials: IdentityFixture.credentials) }
        await fulfillment(of: [gate.cancelled], timeout: 1)
        XCTAssertNil(f.manager.credentialSnapshot(), "Identity is invalid before cancel/join finishes")
        guard case .busy = try await f.manager.refreshToken(ifCurrentCredentialMatches: a) else {
            return XCTFail("Locked replacement must be busy")
        }
        let legacy = try await f.manager.logout(ifCurrentAccessTokenMatches: a.accessToken)
        XCTAssertFalse(legacy)
        let entered = expectation(description: "Logout queued on main actor")
        let logout = f.spawn {
            entered.fulfill()
            return try await f.manager.logout(ifCurrentCredentialMatches: a)
        }
        await fulfillment(of: [entered], timeout: 1)
        await gate.release()
        try await replacement.value
        guard case .stale = try await logout.value else { return XCTFail("Queued A deleted B") }
        let result = try await refresh.value
        switch result {
        case .stale, .busy: break
        case .refreshed: XCTFail("Superseded refresh reported success")
        }
        XCTAssertNotEqual(f.manager.credentialSnapshot()?.sessionIdentity, a.sessionIdentity)
        let deletes = await f.storage.deletes
        XCTAssertEqual(deletes, 0)
    }

    func testSameBearerRefreshPreservesLineageButRejectsOldRevision() async throws {
        let f = await fixture()
        let a = try await f.login()
        guard case .refreshed(let b) = try await f.manager.refreshToken(ifCurrentCredentialMatches: a) else {
            return XCTFail("Expected matching refresh")
        }
        XCTAssertEqual(a.sessionIdentity, b.sessionIdentity)
        XCTAssertEqual(a.accessToken, b.accessToken)
        XCTAssertNotEqual(a, b, "Public equality includes the opaque revision")
        guard case .stale = try await f.manager.logout(ifCurrentCredentialMatches: a) else {
            return XCTFail("Old revision must not revoke refreshed credentials")
        }
        guard case .loggedOut = try await f.manager.logout(ifCurrentCredentialMatches: b) else {
            return XCTFail("Current revision must log out")
        }
        XCTAssertNil(f.manager.credentialSnapshot())
    }

    func testMatchingSingleFlightAndCancelledWaiter() async throws {
        let f = await fixture()
        let a = try await f.login()
        let gate = f.gate()
        await f.client.setRefreshGate(gate)
        let first = f.spawn { try await f.manager.refreshToken(ifCurrentCredentialMatches: a) }
        try await f.wait(gate)
        let entered = expectation(description: "Joiners entered")
        entered.expectedFulfillmentCount = 2
        let second = f.spawn {
            entered.fulfill()
            return try await f.manager.refreshToken(ifCurrentCredentialMatches: a)
        }
        let cancelled = f.spawn {
            entered.fulfill()
            return try await f.manager.refreshToken(ifCurrentCredentialMatches: a)
        }
        await fulfillment(of: [entered], timeout: 1)
        cancelled.cancel()
        await gate.release()
        guard case .refreshed(let one) = try await first.value,
              case .refreshed(let two) = try await second.value else {
            return XCTFail("Both live joiners should succeed")
        }
        XCTAssertEqual(one, two, "All live joiners receive the exact successful revision")
        XCTAssertTrue(f.manager.credentialMatches(one))
        XCTAssertTrue(f.manager.credentialMatches(two))
        do { _ = try await cancelled.value; XCTFail("Cancellation must throw") }
        catch is CancellationError {} catch { XCTFail("Unexpected cancellation error: \(error)") }
        let count = await f.client.refreshes
        XCTAssertEqual(count, 1)
    }

    func testMatchingFailureCleansUpAndThrowsToEveryJoiner() async throws {
        let f = await fixture()
        let a = try await f.login()
        await f.client.setRefreshFailure(true)
        let gate = f.gate()
        await f.client.setRefreshGate(gate)
        let first = f.spawn { try await f.manager.refreshToken(ifCurrentCredentialMatches: a) }
        try await f.wait(gate)
        let entered = expectation(description: "Failure joiner entered")
        let second = f.spawn {
            entered.fulfill()
            return try await f.manager.refreshToken(ifCurrentCredentialMatches: a)
        }
        await fulfillment(of: [entered], timeout: 1)
        await gate.release()
        for task in [first, second] {
            do { _ = try await task.value; XCTFail("Matching failure must throw, not stale") }
            catch AuthError.unauthorized {} catch { XCTFail("Unexpected error: \(error)") }
        }
        XCTAssertNil(f.manager.credentialSnapshot())
        let deletes = await f.storage.deletes
        XCTAssertEqual(deletes, 1)
    }

    func testSupersededFailureDoesNotBecomeReplacementFailure() async throws {
        let f = await fixture()
        let a = try await f.login()
        await f.client.setRefreshFailure(true)
        let gate = f.gate()
        await f.client.setRefreshGate(gate)
        let refresh = f.spawn { try await f.manager.refreshToken(ifCurrentCredentialMatches: a) }
        try await f.wait(gate)
        let replacement = f.spawn { try await f.manager.login(credentials: IdentityFixture.credentials) }
        await fulfillment(of: [gate.cancelled], timeout: 1)
        await gate.release()
        try await replacement.value
        switch try await refresh.value {
        case .stale, .busy: break
        case .refreshed: XCTFail("Superseded failure cannot report B's success")
        }
        XCTAssertNotNil(f.manager.credentialSnapshot())
        let deletes = await f.storage.deletes
        XCTAssertEqual(deletes, 0)
    }

    func testReplacementWaitsForOldFailureCleanupBeforeStoringSameBearer() async throws {
        let f = await fixture()
        let a = try await f.login()
        await f.client.setRefreshFailure(true)
        let deleteGate = f.gate()
        await f.storage.setDeleteGate(deleteGate)
        let refresh = f.spawn { try await f.manager.refreshToken(ifCurrentCredentialMatches: a) }
        try await f.wait(deleteGate)
        XCTAssertNil(f.manager.credentialSnapshot())
        let replacement = f.spawn { try await f.manager.login(credentials: IdentityFixture.credentials) }
        await fulfillment(of: [deleteGate.cancelled], timeout: 1)
        await deleteGate.release()
        try await replacement.value
        switch try await refresh.value {
        case .stale, .busy: break
        case .refreshed: XCTFail("Old cleanup cannot inherit replacement success")
        }
        let b = try XCTUnwrap(f.manager.credentialSnapshot())
        XCTAssertNotEqual(a.sessionIdentity, b.sessionIdentity)
        let stored = try await f.storage.retrieve()
        let deletes = await f.storage.deletes
        XCTAssertEqual(stored?.accessToken, b.accessToken)
        XCTAssertEqual(deletes, 1, "Only A's already-started cleanup is allowed")
    }

    func testCancelledQueuedLogoutLeavesReplacementUsable() async throws {
        let f = await fixture()
        let a = try await f.login()
        let gate = f.gate()
        await f.client.setLoginGate(gate)
        let replacement = f.spawn { try await f.manager.login(credentials: IdentityFixture.credentials) }
        try await f.wait(gate)
        let entered = expectation(description: "Queued cancellable logout entered")
        let logout = f.spawn {
            entered.fulfill()
            return try await f.manager.logout(ifCurrentCredentialMatches: a)
        }
        await fulfillment(of: [entered], timeout: 1)
        logout.cancel()
        await gate.release()
        try await replacement.value
        do { _ = try await logout.value; XCTFail("Cancelled logout must throw") }
        catch is CancellationError {} catch { XCTFail("Unexpected error: \(error)") }
        XCTAssertNotNil(f.manager.credentialSnapshot())
        let deletes = await f.storage.deletes
        XCTAssertEqual(deletes, 0)
    }

    func testCrossManagerSnapshotsCannotAuthorizeOperations() async throws {
        let one = await fixture()
        let two = await fixture()
        let a = try await one.login()
        let b = try await two.login()
        XCTAssertNotEqual(a.sessionIdentity, b.sessionIdentity)
        guard case .stale = try await two.manager.refreshToken(ifCurrentCredentialMatches: a),
              case .stale = try await two.manager.logout(ifCurrentCredentialMatches: a) else {
            return XCTFail("Manager binding must reject foreign snapshots")
        }
        XCTAssertTrue(two.manager.credentialMatches(b))
    }

    func testLoadRegistrationVerificationAndFailedReplacementLineages() async throws {
        let f = await fixture(stored: IdentityFixture.token)
        let loaded = try XCTUnwrap(f.manager.credentialSnapshot())
        let other = await fixture(stored: IdentityFixture.token)
        XCTAssertNotEqual(loaded.sessionIdentity, other.manager.credentialSnapshot()?.sessionIdentity)
        try await f.manager.register(registration: AuthRegistration(username: "memory", email: "memory@example.invalid", password: "memory"))
        let registered = try XCTUnwrap(f.manager.credentialSnapshot())
        XCTAssertNotEqual(loaded.sessionIdentity, registered.sessionIdentity)
        try await f.manager.verifyEmail(token: "memory")
        let verified = try XCTUnwrap(f.manager.credentialSnapshot())
        XCTAssertNotEqual(registered.sessionIdentity, verified.sessionIdentity)
        await f.client.setLoginFailure(true)
        do { _ = try await f.login(); XCTFail("Expected failed replacement") }
        catch AuthError.unauthorized {} catch { XCTFail("Unexpected error: \(error)") }
        XCTAssertNil(f.manager.credentialSnapshot())
    }

    func testFlagOnlyVerificationPreservesCredentialRevision() async throws {
        let f = await fixture()
        let a = try await f.login()
        await f.client.setVerificationToken(false)
        try await f.manager.verifyEmail(token: "memory")
        XCTAssertEqual(f.manager.credentialSnapshot(), a)
    }

    func testValidationCleanupInvalidatesSnapshot() async throws {
        let f = await fixture()
        _ = try await f.login()
        await f.client.setValidationResult(false)
        let valid = try await f.manager.validateCurrentToken(forceServerValidation: true)
        XCTAssertFalse(valid)
        XCTAssertNil(f.manager.credentialSnapshot())
    }

    func testPublicationCallbacksNeverExposeMixedSnapshot() async throws {
        let f = await fixture()
        let a = try await f.login()
        var observed = 0
        let subscription = f.manager.$authState.dropFirst().sink { _ in
            observed += 1
            XCTAssertNil(f.manager.credentialSnapshot())
        }
        defer { subscription.cancel() }
        _ = try await f.manager.refreshToken(ifCurrentCredentialMatches: a)
        _ = try await f.login()
        XCTAssertGreaterThan(observed, 0)
        XCTAssertNotNil(f.manager.credentialSnapshot())
    }

    func testFailedVerificationStoreCannotRegenerateOldLineageThroughFlagPublication() async throws {
        let f = await fixture()
        _ = try await f.login()
        await f.storage.setStoreFailure(true)
        do { try await f.manager.verifyEmail(token: "memory"); XCTFail("Expected storage failure") }
        catch AuthError.noToken {} catch { XCTFail("Unexpected error: \(error)") }
        XCTAssertNil(f.manager.credentialSnapshot())
        await f.client.setVerificationToken(false)
        try await f.manager.verifyEmail(token: "memory")
        XCTAssertNil(f.manager.credentialSnapshot(), "Flag-only publication must not restore invalidated authority")
        await f.storage.setStoreFailure(false)
        _ = try await f.login()
        XCTAssertNotNil(f.manager.credentialSnapshot())
    }

    func testFailedRegistrationStoreLeavesNoSnapshot() async throws {
        let f = await fixture()
        _ = try await f.login()
        await f.storage.setStoreFailure(true)
        do {
            try await f.manager.register(registration: AuthRegistration(username: "memory", email: "memory@example.invalid", password: "memory"))
            XCTFail("Expected storage failure")
        } catch AuthError.noToken {} catch { XCTFail("Unexpected error: \(error)") }
        XCTAssertNil(f.manager.credentialSnapshot())
    }

    func testMatchingLogoutFailureStillRevokesIdentityAndThrows() async throws {
        let f = await fixture()
        let a = try await f.login()
        await f.client.setLogoutFailure(true)
        do { _ = try await f.manager.logout(ifCurrentCredentialMatches: a); XCTFail("Expected remote failure") }
        catch AuthError.unauthorized {} catch { XCTFail("Unexpected error: \(error)") }
        XCTAssertNil(f.manager.credentialSnapshot())
        let stored = try await f.storage.retrieve()
        XCTAssertNil(stored)
    }

    func testAlreadyCancelledConditionalOperationsDoNotMutateIdentity() async throws {
        let f = await fixture()
        let a = try await f.login()
        let gate = f.gate()
        let operation = f.spawn {
            await gate.pass()
            return try await f.manager.logout(ifCurrentCredentialMatches: a)
        }
        try await f.wait(gate)
        operation.cancel()
        await gate.release()
        do { _ = try await operation.value; XCTFail("Expected cancellation") }
        catch is CancellationError {} catch { XCTFail("Unexpected error: \(error)") }
        XCTAssertEqual(f.manager.credentialSnapshot(), a)
        let refreshGate = f.gate()
        let refresh = f.spawn {
            await refreshGate.pass()
            return try await f.manager.refreshToken(ifCurrentCredentialMatches: a)
        }
        try await f.wait(refreshGate)
        refresh.cancel()
        await refreshGate.release()
        do { _ = try await refresh.value; XCTFail("Expected cancellation") }
        catch is CancellationError {} catch { XCTFail("Unexpected error: \(error)") }
        XCTAssertEqual(f.manager.credentialSnapshot(), a)
        let count = await f.client.refreshes
        XCTAssertEqual(count, 0)
    }

    func testDescriptionsRedactBearerAndHeader() async throws {
        let f = await fixture()
        let a = try await f.login()
        for value in [String(describing: a), String(reflecting: a), String(describing: a.sessionIdentity), String(reflecting: a.sessionIdentity)] {
            XCTAssertFalse(value.contains(a.accessToken))
            XCTAssertFalse(value.contains(a.authorizationHeader))
        }
    }
}

// Shared, memory-only fixtures for both new suites. No preferences are needed:
// AuthManager has no preferences dependency and storage never accesses defaults.
@MainActor
final class IdentityFixture {
    static var token: AuthToken { AuthToken(accessToken: "synthetic-identical-bearer", refreshToken: "synthetic-refresh", expiresIn: 3600) }
    static var credentials: AuthCredentials { AuthCredentials(username: "memory", password: "memory") }
    let client = IdentityClient()
    let storage: IdentityStorage
    let transport = IdentityTransport()
    let manager: AuthManager
    private var gates: [IdentityGate] = []
    private var cancellations: [() -> Void] = []
    private var joins: [() async -> Void] = []

    init(stored: AuthToken? = nil) {
        storage = IdentityStorage(token: stored)
        let transport = self.transport
        manager = AuthManager(client: client, storage: storage, requestTransport: { request in
            try await transport.send(request)
        })
    }

    func login() async throws -> AuthCredentialSnapshot {
        try await manager.login(credentials: Self.credentials)
        return try XCTUnwrap(manager.credentialSnapshot())
    }

    func gate() -> IdentityGate {
        let gate = IdentityGate()
        gates.append(gate)
        return gate
    }

    func wait(_ gate: IdentityGate) async throws {
        let result = await XCTWaiter.fulfillment(of: [gate.entered], timeout: 1)
        guard result == .completed, await gate.didEnter else { throw IdentityTestError.gateNotEntered }
    }

    func spawn<T: Sendable>(_ operation: @escaping @MainActor () async throws -> T) -> Task<T, Error> {
        let task = Task { @MainActor in try await operation() }
        cancellations.append { task.cancel() }
        joins.append { _ = await task.result }
        return task
    }

    func cleanup() async {
        // Latched releases also cover tasks that have not reached their gates.
        for gate in gates { await gate.release() }
        for cancel in cancellations { cancel() }
        for join in joins { await join() }
        await manager.waitForInitialTokenLoad()
        cancellations.removeAll()
        joins.removeAll()
    }
}

enum IdentityTestError: Error { case gateNotEntered, unexpectedTransport }

actor IdentityGate {
    nonisolated let entered = XCTestExpectation(description: "Memory gate entered")
    nonisolated let cancelled = XCTestExpectation(description: "Memory gate cancellation observed")
    private(set) var didEnter = false
    private var released = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func pass() async {
        if !didEnter { didEnter = true; entered.fulfill() }
        guard !released else { return }
        await withTaskCancellationHandler {
            await withCheckedContinuation { waiters.append($0) }
        } onCancel: {
            self.cancelled.fulfill()
        }
    }

    func release() {
        released = true
        let pending = waiters
        waiters.removeAll()
        pending.forEach { $0.resume() }
    }
}

actor IdentityStorage: TokenStorage {
    private var token: AuthToken?
    private(set) var deletes = 0
    private var storeFailure = false
    private var deleteGate: IdentityGate?
    init(token: AuthToken?) { self.token = token }
    func setDeleteGate(_ gate: IdentityGate) { deleteGate = gate }
    func setStoreFailure(_ value: Bool) { storeFailure = value }
    func store(_ token: AuthToken) async throws {
        if storeFailure { throw AuthError.noToken }
        self.token = token
    }
    func retrieve() async throws -> AuthToken? { token }
    func delete() async throws {
        deletes += 1
        await deleteGate?.pass()
        token = nil
    }
}

actor IdentityClient: AuthClientProtocol {
    private var refreshGate: IdentityGate?
    private var loginGate: IdentityGate?
    private var refreshFailure = false
    private var loginFailure = false
    private var logoutFailure = false
    private var verificationToken = true
    private var validationResult = true
    private(set) var refreshes = 0
    private(set) var logouts = 0
    func setRefreshGate(_ gate: IdentityGate) { refreshGate = gate }
    func setLoginGate(_ gate: IdentityGate) { loginGate = gate }
    func setRefreshFailure(_ value: Bool) { refreshFailure = value }
    func setLoginFailure(_ value: Bool) { loginFailure = value }
    func setLogoutFailure(_ value: Bool) { logoutFailure = value }
    func setVerificationToken(_ value: Bool) { verificationToken = value }
    func setValidationResult(_ value: Bool) { validationResult = value }
    private func token() -> AuthToken { AuthToken(accessToken: "synthetic-identical-bearer", refreshToken: "synthetic-refresh", expiresIn: 3600) }
    func login(credentials: AuthCredentials) async throws -> AuthToken {
        await loginGate?.pass()
        if loginFailure { throw AuthError.unauthorized }
        return token()
    }
    func register(registration: AuthRegistration) async throws -> AuthToken { token() }
    func refreshToken(_ token: AuthToken) async throws -> AuthToken {
        refreshes += 1
        await refreshGate?.pass()
        if refreshFailure { throw AuthError.unauthorized }
        return self.token()
    }
    func logout(token: AuthToken) async throws {
        logouts += 1
        if logoutFailure { throw AuthError.unauthorized }
    }
    func validateToken(_ token: AuthToken) async throws -> Bool { validationResult }
    func verifyEmail(token: String) async throws -> VerifyEmailResponse {
        VerifyEmailResponse(success: true, message: "memory", token: verificationToken ? "synthetic-identical-bearer" : nil, userId: 1)
    }
    func getProfile(token: AuthToken) async throws -> UserProfile { throw AuthError.noToken }
    func listUsers(token: AuthToken) async throws -> [UserProfile] { throw AuthError.noToken }
    func resendVerificationEmail(email: String) async throws -> ResendVerificationResponse { throw AuthError.noToken }
    func forgotPassword(email: String) async throws -> ForgotPasswordResponse { throw AuthError.noToken }
    func resetPassword(token: String, newPassword: String) async throws -> ResetPasswordResponse { throw AuthError.noToken }
    func changePassword(token: AuthToken, currentPassword: String, newPassword: String) async throws -> ChangePasswordResponse { throw AuthError.noToken }
}

actor IdentityTransport {
    struct Reply {
        let status: Int
        let data: Data
        let gate: IdentityGate?
        let nonHTTP: Bool
        init(_ status: Int, data: Data = Data(), gate: IdentityGate? = nil, nonHTTP: Bool = false) {
            self.status = status
            self.data = data
            self.gate = gate
            self.nonHTTP = nonHTTP
        }
    }
    private var replies: [Reply] = []
    private(set) var requests: [URLRequest] = []
    func setReplies(_ replies: [Reply]) { self.replies = replies }
    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        guard !replies.isEmpty else { throw IdentityTestError.unexpectedTransport }
        let reply = replies.removeFirst()
        await reply.gate?.pass()
        try Task.checkCancellation()
        guard let url = request.url else { throw AuthError.invalidURL }
        if reply.nonHTTP {
            return (reply.data, URLResponse(url: url, mimeType: nil, expectedContentLength: reply.data.count, textEncodingName: nil))
        }
        guard let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: nil, headerFields: nil) else {
            throw AuthError.invalidResponse
        }
        return (reply.data, response)
    }
}
