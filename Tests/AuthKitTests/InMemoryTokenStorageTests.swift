import XCTest
@testable import AuthKit

final class InMemoryTokenStorageTests: XCTestCase {
    func testStoresRetrievesAndDeletesWhileCounting() async throws {
        let storage = InMemoryTokenStorage()
        let token = AuthToken(accessToken: "memory-access", refreshToken: "memory-refresh")

        let initial = try await storage.retrieve()
        XCTAssertNil(initial)
        try await storage.store(token)
        let stored = try await storage.retrieve()
        XCTAssertEqual(stored, token)
        try await storage.delete()
        let afterDelete = try await storage.retrieve()
        XCTAssertNil(afterDelete)

        let counts = await (storage.storeCount, storage.retrieveCount, storage.deleteCount)
        XCTAssertEqual(counts.0, 1)
        XCTAssertEqual(counts.1, 3)
        XCTAssertEqual(counts.2, 1)
    }

    func testInjectedFailureLeavesTokenUnchangedUntilCleared() async throws {
        let token = AuthToken(accessToken: "kept-access")
        let storage = InMemoryTokenStorage(token: token)
        await storage.setFailure(AuthError.noToken, for: .delete)

        do {
            try await storage.delete()
            XCTFail("Expected injected delete failure")
        } catch AuthError.noToken {
            // Expected.
        }
        let kept = await storage.token
        XCTAssertEqual(kept, token)

        await storage.setFailure(nil, for: .delete)
        try await storage.delete()
        let cleared = await storage.token
        XCTAssertNil(cleared)
        let deletes = await storage.deleteCount
        XCTAssertEqual(deletes, 2)
    }
}
