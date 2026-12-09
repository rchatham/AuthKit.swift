import Combine
import Foundation
import XCTest
@testable import AuthKit

/// Source-only regressions; execution requires separate runtime authorization.
@MainActor
final class AuthManagerReadinessTests: XCTestCase {
    private func fixture(stored: AuthToken? = nil) -> IdentityFixture {
        let fixture = IdentityFixture(stored: stored)
        addTeardownBlock {
            await MainActor.run { fixture.manager.readinessTestHook = nil }
            await fixture.cleanup()
        }
        return fixture
    }

    private func readyFixture() async -> IdentityFixture {
        let f = fixture()
        await f.manager.waitForInitialTokenLoad()
        return f
    }

    func testInitialLoadIsPendingBeforeTaskStartsAndSettlesUnauthenticated() async throws {
        let f = fixture()
        // No suspension since construction: the startup Task has not run.
        XCTAssertEqual(f.manager.credentialReadiness, .settling)
        XCTAssertNil(f.manager.credentialSnapshot())
        var events: [AuthCredentialReadiness] = []
        let subscription = f.manager.credentialReadinessDidChange.sink {
            events.append(f.manager.credentialReadiness)
        }
        defer { subscription.cancel() }
        await f.manager.waitForInitialTokenLoad()
        XCTAssertEqual(events, [.unauthenticated])
        XCTAssertEqual(f.manager.credentialReadiness, .unauthenticated)
        XCTAssertNil(f.manager.credentialSnapshot())
    }

    func testAlreadyReadySubscriptionExplicitReconciliationNeedsNoReplay() async throws {
        let f = await readyFixture()
        let snapshot = try await f.login()
        var signals = 0
        let subscription = f.manager.credentialReadinessDidChange.sink { signals += 1 }
        defer { subscription.cancel() }
        XCTAssertEqual(signals, 0)
        XCTAssertEqual(f.manager.credentialReadiness, .authenticated(snapshot.sessionIdentity))
        XCTAssertEqual(f.manager.credentialSnapshot(), snapshot)
    }

    func testStoredLoadPublicationRemainsSettlingThroughStoreCompletion() async throws {
        let f = fixture(stored: IdentityFixture.token)
        let gate = f.gate()
        f.manager.readinessTestHook = { phase in
            if case .publicationBeforeStore = phase { await gate.pass() }
        }
        var events: [AuthCredentialReadiness] = []
        let subscription = f.manager.credentialReadinessDidChange.sink {
            events.append(f.manager.credentialReadiness)
        }
        defer { subscription.cancel() }
        try await f.wait(gate)
        XCTAssertTrue(f.manager.isAuthenticated, "Published state is not readiness")
        XCTAssertEqual(f.manager.credentialReadiness, .settling)
        XCTAssertNil(f.manager.credentialSnapshot())
        XCTAssertTrue(events.isEmpty)
        await gate.release()
        await f.manager.waitForInitialTokenLoad()
        let snapshot = try XCTUnwrap(f.manager.credentialSnapshot())
        XCTAssertEqual(events, [.authenticated(snapshot.sessionIdentity)])
    }

    func testSupersededStartupCannotHideOrOverwriteNewLogin() async throws {
        let f = fixture(stored: IdentityFixture.token)
        let gate = f.gate()
        f.manager.readinessTestHook = { phase in
            if case .initialLoadBeforeAcquisition = phase { await gate.pass() }
        }
        try await f.wait(gate)
        let login = try await f.login()
        XCTAssertEqual(f.manager.credentialReadiness, .authenticated(login.sessionIdentity))
        XCTAssertEqual(f.manager.credentialSnapshot(), login)
        await gate.release()
        await f.manager.waitForInitialTokenLoad()
        XCTAssertEqual(f.manager.credentialSnapshot(), login)
    }

    func testNewLoginReadinessFollowsPublicationAndTransitionRelease() async throws {
        let f = await readyFixture()
        let gate = f.gate()
        f.manager.readinessTestHook = { phase in
            if case .publicationBeforeStore = phase, f.manager.isAuthenticated { await gate.pass() }
        }
        var events: [AuthCredentialReadiness] = []
        let subscription = f.manager.credentialReadinessDidChange.sink {
            let readiness = f.manager.credentialReadiness
            events.append(readiness)
            if case .authenticated(let identity) = readiness {
                XCTAssertEqual(f.manager.credentialSnapshot()?.sessionIdentity, identity)
            } else { XCTAssertNil(f.manager.credentialSnapshot()) }
        }
        defer { subscription.cancel() }
        let login = f.spawn { try await f.manager.login(credentials: IdentityFixture.credentials) }
        try await f.wait(gate)
        XCTAssertTrue(events.isEmpty, "No callbacks inside publication/transition ownership")
        XCTAssertEqual(f.manager.credentialReadiness, .settling)
        await gate.release()
        try await login.value
        let snapshot = try XCTUnwrap(f.manager.credentialSnapshot())
        XCTAssertEqual(events, [.authenticated(snapshot.sessionIdentity)])
    }

    func testQueuedTransitionsHaveNoIntermediateSettledIdentity() async throws {
        let f = await readyFixture()
        _ = try await f.login()
        let gate = f.gate()
        await f.client.setLoginGate(gate)
        var events: [AuthCredentialReadiness] = []
        let subscription = f.manager.credentialReadinessDidChange.sink {
            events.append(f.manager.credentialReadiness)
        }
        defer { subscription.cancel() }
        let first = f.spawn { try await f.manager.login(credentials: IdentityFixture.credentials) }
        try await f.wait(gate)
        let entered = expectation(description: "Second transition queued")
        let second = f.spawn {
            entered.fulfill()
            try await f.manager.login(credentials: IdentityFixture.credentials)
        }
        await fulfillment(of: [entered], timeout: 1)
        XCTAssertTrue(events.isEmpty)
        XCTAssertEqual(f.manager.credentialReadiness, .settling)
        await gate.release()
        try await first.value
        try await second.value
        let snapshot = try XCTUnwrap(f.manager.credentialSnapshot())
        XCTAssertEqual(events, [.authenticated(snapshot.sessionIdentity)])
    }

    func testRefreshKeepsOldAuthorityDuringHTTPButWaitsForActualCompletion() async throws {
        let f = await readyFixture()
        let old = try await f.login()
        let http = f.gate()
        let completion = f.gate()
        await f.client.setRefreshGate(http)
        f.manager.readinessTestHook = { phase in
            if case .refreshBeforeTaskCompletion = phase { await completion.pass() }
        }
        var events: [AuthCredentialReadiness] = []
        let subscription = f.manager.credentialReadinessDidChange.sink {
            events.append(f.manager.credentialReadiness)
        }
        defer { subscription.cancel() }
        let task = f.spawn { try await f.manager.refreshToken(ifCurrentCredentialMatches: old) }
        try await f.wait(http)
        XCTAssertEqual(f.manager.credentialSnapshot(), old)
        XCTAssertEqual(f.manager.credentialReadiness, .authenticated(old.sessionIdentity))
        XCTAssertTrue(events.isEmpty)
        await http.release()
        try await f.wait(completion)
        XCTAssertTrue(events.isEmpty)
        XCTAssertEqual(f.manager.credentialReadiness, .settling)
        XCTAssertNil(f.manager.credentialSnapshot())
        guard case .busy = try await f.manager.refreshToken(ifCurrentCredentialMatches: old) else {
            return XCTFail("Unfinished publication must not select a refresh")
        }
        await completion.release()
        guard case .refreshed(let refreshed) = try await task.value else {
            return XCTFail("Expected refresh receipt")
        }
        XCTAssertEqual(refreshed.sessionIdentity, old.sessionIdentity)
        XCTAssertNotEqual(refreshed, old)
        XCTAssertEqual(f.manager.credentialSnapshot(), refreshed)
        XCTAssertEqual(events, [.authenticated(old.sessionIdentity)])
    }

    func testSharedWaitersAndReadyObserverSelectNewOperationNotCompletedOne() async throws {
        let f = await readyFixture()
        let old = try await f.login()
        let firstHTTP = f.gate()
        let secondHTTP = f.gate()
        let delayedFinalizer = f.gate()
        var finalizerCount = 0
        f.manager.readinessTestHook = { phase in
            if case .refreshAfterTaskCompletion = phase {
                finalizerCount += 1
                if finalizerCount == 1 { await delayedFinalizer.pass() }
            }
        }
        await f.client.setRefreshGate(firstHTTP)
        var observerTask: Task<AuthCredentialRefreshResult, Error>?
        var selected: AuthCredentialSnapshot?
        let subscription = f.manager.credentialReadinessDidChange.sink {
            // Reentrant subscription and repeated synchronous reconciliation must
            // never expose a partial revision or require a replay/delayed poll.
            let nested = f.manager.credentialReadinessDidChange.sink { _ in }
            defer { nested.cancel() }
            guard case .authenticated = f.manager.credentialReadiness,
                  observerTask == nil, let snapshot = f.manager.credentialSnapshot() else { return }
            selected = snapshot
            observerTask = f.spawn {
                await f.client.setRefreshGate(secondHTTP)
                return try await f.manager.refreshToken(ifCurrentCredentialMatches: snapshot)
            }
        }
        defer { subscription.cancel() }
        let first = f.spawn { try await f.manager.refreshToken(ifCurrentCredentialMatches: old) }
        try await f.wait(firstHTTP)
        let entered = expectation(description: "Shared waiter selected")
        let second = f.spawn {
            entered.fulfill()
            return try await f.manager.refreshToken(ifCurrentCredentialMatches: old)
        }
        await fulfillment(of: [entered], timeout: 1)
        await firstHTTP.release()
        try await f.wait(delayedFinalizer)
        try await f.wait(secondHTTP)
        // One waiter finalized and the observer selected a new operation; now
        // let the old waiter's delayed ID-guarded finalizer run against it.
        await delayedFinalizer.release()
        guard case .refreshed(let one) = try await first.value,
              case .refreshed(let two) = try await second.value else {
            return XCTFail("Both receipts remain current during second HTTP preparation")
        }
        XCTAssertEqual(one, two)
        XCTAssertEqual(one, selected)
        let count = await f.client.refreshes
        XCTAssertEqual(count, 2, "Ready observer must not join the completed old operation")
        let joined = expectation(description: "New operation joiner selected")
        let newJoiner = f.spawn {
            joined.fulfill()
            return try await f.manager.refreshToken(ifCurrentCredentialMatches: one)
        }
        await fulfillment(of: [joined], timeout: 1)
        await secondHTTP.release()
        let observed = try XCTUnwrap(observerTask)
        guard case .refreshed(let latest) = try await observed.value else {
            return XCTFail("Old waiter cleanup must not detach the newer operation")
        }
        XCTAssertNotEqual(latest, one)
        XCTAssertEqual(latest.sessionIdentity, one.sessionIdentity)
        XCTAssertEqual(f.manager.credentialSnapshot(), latest)
        guard case .refreshed(let joinedSnapshot) = try await newJoiner.value else {
            return XCTFail("New operation must remain joinable after old finalizer")
        }
        XCTAssertEqual(joinedSnapshot, latest)
        let finalCount = await f.client.refreshes
        XCTAssertEqual(finalCount, 2)
    }

    func testRefreshFailureSettlesUnauthenticatedOnlyAfterCleanup() async throws {
        let f = await readyFixture()
        let old = try await f.login()
        await f.client.setRefreshFailure(true)
        let cleanup = f.gate()
        await f.storage.setDeleteGate(cleanup)
        var events: [AuthCredentialReadiness] = []
        let subscription = f.manager.credentialReadinessDidChange.sink {
            events.append(f.manager.credentialReadiness)
        }
        defer { subscription.cancel() }
        let task = f.spawn { try await f.manager.refreshToken(ifCurrentCredentialMatches: old) }
        try await f.wait(cleanup)
        XCTAssertTrue(events.isEmpty)
        XCTAssertEqual(f.manager.credentialReadiness, .settling)
        XCTAssertNil(f.manager.credentialSnapshot())
        await cleanup.release()
        do { _ = try await task.value; XCTFail("Expected matching refresh failure") }
        catch AuthError.unauthorized {} catch { XCTFail("Unexpected error: \(error)") }
        XCTAssertEqual(events, [.unauthenticated])
        XCTAssertEqual(f.manager.credentialReadiness, .unauthenticated)
    }

    func testReplacementCancelJoinNeverSettlesOldRefresh() async throws {
        let f = await readyFixture()
        let old = try await f.login()
        let http = f.gate()
        await f.client.setRefreshGate(http)
        var events: [AuthCredentialReadiness] = []
        let subscription = f.manager.credentialReadinessDidChange.sink {
            events.append(f.manager.credentialReadiness)
        }
        defer { subscription.cancel() }
        let refresh = f.spawn { try await f.manager.refreshToken(ifCurrentCredentialMatches: old) }
        try await f.wait(http)
        let replacement = f.spawn { try await f.manager.login(credentials: IdentityFixture.credentials) }
        await fulfillment(of: [http.cancelled], timeout: 1)
        XCTAssertTrue(events.isEmpty)
        XCTAssertEqual(f.manager.credentialReadiness, .settling)
        XCTAssertNil(f.manager.credentialSnapshot())
        await http.release()
        try await replacement.value
        switch try await refresh.value {
        case .busy, .stale: break
        case .refreshed: XCTFail("Cancelled old operation must not adopt replacement")
        }
        let current = try XCTUnwrap(f.manager.credentialSnapshot())
        XCTAssertNotEqual(current.sessionIdentity, old.sessionIdentity)
        XCTAssertEqual(events, [.authenticated(current.sessionIdentity)])
    }

    func testCancelledWaiterStillFinalizesCompletedOperationForReadiness() async throws {
        let f = await readyFixture()
        let old = try await f.login()
        let completion = f.gate()
        f.manager.readinessTestHook = { phase in
            if case .refreshBeforeTaskCompletion = phase { await completion.pass() }
        }
        let refresh = f.spawn { try await f.manager.refreshToken(ifCurrentCredentialMatches: old) }
        try await f.wait(completion)
        refresh.cancel()
        await completion.release()
        do { _ = try await refresh.value; XCTFail("Cancelled waiter must throw") }
        catch is CancellationError {} catch { XCTFail("Unexpected error: \(error)") }
        XCTAssertEqual(f.manager.credentialReadiness, .authenticated(old.sessionIdentity))
        XCTAssertNotEqual(f.manager.credentialSnapshot(), old)
    }

    func testLogoutDistinguishesSettlingFromStableUnauthenticated() async throws {
        let f = await readyFixture()
        let old = try await f.login()
        let cleanup = f.gate()
        await f.storage.setDeleteGate(cleanup)
        var events: [AuthCredentialReadiness] = []
        let subscription = f.manager.credentialReadinessDidChange.sink {
            events.append(f.manager.credentialReadiness)
        }
        defer { subscription.cancel() }
        let logout = f.spawn { try await f.manager.logout(ifCurrentCredentialMatches: old) }
        try await f.wait(cleanup)
        XCTAssertEqual(f.manager.credentialReadiness, .settling)
        await cleanup.release()
        guard case .loggedOut = try await logout.value else { return XCTFail("Expected logout") }
        XCTAssertEqual(events, [.unauthenticated])
        XCTAssertEqual(f.manager.credentialReadiness, .unauthenticated)
        XCTAssertNil(f.manager.credentialSnapshot())
    }
}
