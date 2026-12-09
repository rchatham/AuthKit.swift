import Foundation
import XCTest
@testable import AuthKit

@MainActor
final class AuthManagerRequestIdentityTests: XCTestCase {
    private struct Payload: Codable, Equatable { let value: String }
    private func fixture() async throws -> IdentityFixture {
        let f = IdentityFixture()
        addTeardownBlock { await f.cleanup() }
        await f.manager.waitForInitialTokenLoad()
        _ = try await f.login()
        return f
    }
    private func url() throws -> URL { try XCTUnwrap(URL(string: "https://memory.invalid/resource")) }

    func testOld401AfterIdenticalBearerReplacementCannotRefreshOrRetry() async throws {
        let f = try await fixture()
        let gate = f.gate()
        await f.transport.setReplies([.init(401, gate: gate)])
        let url = try url()
        let request = f.spawn { try await f.manager.getData(url) }
        try await f.wait(gate)
        let b = try await f.login()
        await gate.release()
        do { _ = try await request.value; XCTFail("Stale 401 must be unauthorized") }
        catch AuthError.unauthorized {} catch { XCTFail("Unexpected error: \(error)") }
        let requests = await f.transport.requests
        let refreshes = await f.client.refreshes
        let deletes = await f.storage.deletes
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(refreshes, 0)
        XCTAssertEqual(deletes, 0)
        XCTAssertTrue(f.manager.credentialMatches(b))
    }

    func test401WhileReplacementBusyDoesNotCleanUpOrRetry() async throws {
        let f = try await fixture()
        let responseGate = f.gate()
        await f.transport.setReplies([.init(401, gate: responseGate)])
        let url = try url()
        let request = f.spawn { try await f.manager.getData(url) }
        try await f.wait(responseGate)
        let loginGate = f.gate()
        await f.client.setLoginGate(loginGate)
        let login = f.spawn { try await f.manager.login(credentials: IdentityFixture.credentials) }
        try await f.wait(loginGate)
        await responseGate.release()
        do { _ = try await request.value; XCTFail("Busy 401 must be unauthorized") }
        catch AuthError.unauthorized {} catch { XCTFail("Unexpected error: \(error)") }
        let count = await f.client.refreshes
        XCTAssertEqual(count, 0)
        await loginGate.release()
        try await login.value
        let deletes = await f.storage.deletes
        XCTAssertEqual(deletes, 0)
    }

    func testRetryOnceRetainsMethodBodyHeadersAndUsesReturnedRevision() async throws {
        let f = try await fixture()
        let before = try XCTUnwrap(f.manager.credentialSnapshot())
        let body = Data("body".utf8)
        let data = try JSONEncoder().encode(Payload(value: "ok"))
        await f.transport.setReplies([.init(401), .init(200, data: data)])
        let value: Payload = try await f.manager.request(try url(), method: "CUSTOM", headers: ["Content-Type": "memory/type", "Accept": "memory/accept", "X-Memory": "yes"], body: body)
        XCTAssertEqual(value, Payload(value: "ok"))
        let requests = await f.transport.requests
        XCTAssertEqual(requests.count, 2)
        for request in requests {
            XCTAssertEqual(request.httpMethod, "CUSTOM")
            XCTAssertEqual(request.httpBody, body)
            XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "memory/type")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "memory/accept")
            XCTAssertEqual(request.value(forHTTPHeaderField: "X-Memory"), "yes")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), before.authorizationHeader)
        }
        XCTAssertFalse(f.manager.credentialMatches(before))
        XCTAssertEqual(f.manager.credentialSnapshot()?.sessionIdentity, before.sessionIdentity)
        let count = await f.client.refreshes
        XCTAssertEqual(count, 1)
    }

    func testSecond401EndsTheSessionWithoutRefreshingAgain() async throws {
        let f = try await fixture()
        await f.transport.setReplies([.init(401), .init(401)])
        do { _ = try await f.manager.getData(try url()); XCTFail("Second 401 must throw") }
        catch AuthError.tokenExpired {} catch { XCTFail("Unexpected error: \(error)") }
        let count = await f.client.refreshes
        let requests = await f.transport.requests
        let deletes = await f.storage.deletes
        XCTAssertEqual(count, 1)
        XCTAssertEqual(requests.count, 2)
        // A rejected refreshed credential is a final rejection: that session is ended.
        XCTAssertEqual(deletes, 1)
        XCTAssertNil(f.manager.credentialSnapshot())
    }

    func testCustomAuthorizationOverrideDisablesRefreshEvenForIdenticalHeader() async throws {
        let f = try await fixture()
        let snapshot = try XCTUnwrap(f.manager.credentialSnapshot())
        for authorization in ["Custom synthetic", snapshot.authorizationHeader] {
            await f.transport.setReplies([.init(401)])
            do {
                _ = try await f.manager.getData(try url(), headers: ["aUtHoRiZaTiOn": authorization])
                XCTFail("Override is not SDK refresh authority")
            } catch AuthError.unauthorized {} catch { XCTFail("Unexpected error: \(error)") }
        }
        let count = await f.client.refreshes
        let requests = await f.transport.requests
        XCTAssertEqual(count, 0)
        XCTAssertEqual(requests.count, 2)
        XCTAssertEqual(requests.first?.value(forHTTPHeaderField: "Authorization"), "Custom synthetic")
    }

    func testCancellationDuring401RefreshPropagatesWithoutRetry() async throws {
        let f = try await fixture()
        let gate = f.gate()
        await f.client.setRefreshGate(gate)
        await f.transport.setReplies([.init(401)])
        let url = try url()
        let request = f.spawn { try await f.manager.getData(url) }
        try await f.wait(gate)
        request.cancel()
        await gate.release()
        do { _ = try await request.value; XCTFail("Cancellation must not map to unauthorized") }
        catch is CancellationError {} catch { XCTFail("Unexpected error: \(error)") }
        let requests = await f.transport.requests
        XCTAssertEqual(requests.count, 1)
    }

    func testInitialErrorStatusesAndLegacyRetryStatusContract() async throws {
        let f = try await fixture()
        for status in [403, 503] {
            await f.transport.setReplies([.init(status, data: Data("memory error".utf8))])
            do { _ = try await f.manager.getData(try url()); XCTFail("Initial status must throw") }
            catch AuthError.serverError(let code, let message) {
                XCTAssertEqual(code, status)
                XCTAssertEqual(message, "memory error")
            } catch { XCTFail("Unexpected error: \(error)") }
        }
        await f.transport.setReplies([.init(401), .init(503)])
        let (_, response) = try await f.manager.getData(try url())
        XCTAssertEqual(response.statusCode, 503, "Preserve existing non-401 retry response handling")
    }

    func testEmptyResponsesJSONDecodingAndConvenienceMethods() async throws {
        let f = try await fixture()
        let url = try url()
        let payload = Payload(value: "memory")
        await f.transport.setReplies([.init(204), .init(204), .init(204), .init(204)])
        try await f.manager.post(url, body: payload)
        try await f.manager.put(url, body: payload)
        try await f.manager.patch(url, body: payload)
        try await f.manager.delete(url)
        let requests = await f.transport.requests
        XCTAssertEqual(requests.map(\.httpMethod), ["POST", "PUT", "PATCH", "DELETE"])
        for request in requests.prefix(3) {
            XCTAssertEqual(request.httpBody, try JSONEncoder().encode(payload))
            XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        }
        XCTAssertNil(requests.last?.httpBody)
        await f.transport.setReplies([.init(200, data: Data("invalid JSON".utf8))])
        do { let _: Payload = try await f.manager.get(url); XCTFail("Invalid JSON must throw") }
        catch AuthError.decodingError {} catch { XCTFail("Unexpected error: \(error)") }
    }

    func testDelayed401AfterSameBearerRefreshRetriesWithCurrentRevisionWithoutRefreshingAgain() async throws {
        let f = try await fixture()
        let a = try XCTUnwrap(f.manager.credentialSnapshot())
        let gate = f.gate()
        await f.transport.setReplies([.init(401, gate: gate), .init(200)])
        let url = try url()
        let request = f.spawn { try await f.manager.getData(url) }
        try await f.wait(gate)
        guard case .refreshed(let b) = try await f.manager.refreshToken(ifCurrentCredentialMatches: a) else {
            return XCTFail("Expected refresh")
        }
        await gate.release()
        // The old revision's 401 says nothing about the refreshed credential of
        // the same session, so the request is sent once more with it.
        _ = try await request.value
        XCTAssertEqual(f.manager.credentialSnapshot(), b)
        let count = await f.client.refreshes
        let requests = await f.transport.requests
        XCTAssertEqual(count, 1, "The old revision must not refresh twice")
        XCTAssertEqual(requests.count, 2)
        XCTAssertEqual(requests.last?.value(forHTTPHeaderField: "Authorization"), b.authorizationHeader)
    }

    func testCapturedNoRefreshEligibilityAndMatchingFailure() async throws {
        let f = try await fixture()
        try await f.manager.verifyEmail(token: "memory") // Token-bearing verification has no refresh token.
        await f.transport.setReplies([.init(401)])
        // A rejected session that cannot be refreshed is ended without a refresh attempt.
        do { _ = try await f.manager.getData(try url()); XCTFail("No refresh authority") }
        catch AuthError.tokenExpired {} catch { XCTFail("Unexpected error: \(error)") }
        let count = await f.client.refreshes
        XCTAssertEqual(count, 0)
        XCTAssertNil(f.manager.credentialSnapshot())
        let deletesAfterUnrefreshable = await f.storage.deletes
        XCTAssertEqual(deletesAfterUnrefreshable, 1)
        _ = try await f.login()
        await f.client.setRefreshFailure(true)
        await f.transport.setReplies([.init(401)])
        do { _ = try await f.manager.getData(try url()); XCTFail("Matching refresh failure") }
        catch AuthError.tokenExpired {} catch { XCTFail("Unexpected error: \(error)") }
        XCTAssertNil(f.manager.credentialSnapshot())
        let deletes = await f.storage.deletes
        XCTAssertEqual(deletes, 2)
    }

    func testRawPostAndISO8601Decoding() async throws {
        struct Dated: Decodable { let date: Date }
        let f = try await fixture()
        let raw = Data("raw memory body".utf8)
        await f.transport.setReplies([.init(200, data: Data("{\"date\":\"2020-01-01T00:00:00Z\"}".utf8))])
        let decoded: Dated = try await f.manager.post(try url(), data: raw)
        XCTAssertEqual(decoded.date.timeIntervalSince1970, 1577836800, accuracy: 0.001)
        let requests = await f.transport.requests
        XCTAssertEqual(requests.first?.httpMethod, "POST")
        XCTAssertEqual(requests.first?.httpBody, raw)
    }

    func testNonHTTPResponseContracts() async throws {
        let f = try await fixture()
        await f.transport.setReplies([.init(200, nonHTTP: true)])
        do { _ = try await f.manager.getData(try url()); XCTFail("Initial non-HTTP response") }
        catch AuthError.invalidResponse {} catch { XCTFail("Unexpected error: \(error)") }
        await f.transport.setReplies([.init(401), .init(200, nonHTTP: true)])
        do { _ = try await f.manager.getData(try url()); XCTFail("Retry non-HTTP response") }
        catch AuthError.invalidResponse {} catch { XCTFail("Unexpected error: \(error)") }
    }

    func testRequestWithoutSnapshotDoesNotDispatch() async throws {
        let f = try await fixture()
        try await f.manager.logout()
        do { _ = try await f.manager.getData(try url()); XCTFail("Missing credentials must throw") }
        catch AuthError.noToken {} catch { XCTFail("Unexpected error: \(error)") }
        let requests = await f.transport.requests
        XCTAssertTrue(requests.isEmpty)
    }
}
