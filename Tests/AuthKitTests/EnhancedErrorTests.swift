import XCTest
@testable import AuthKit

final class EnhancedErrorTests: XCTestCase {

    // MARK: - AccountLockDetails Tests

    func testAccountLockDetailsInit() {
        let unlockTime = Date().addingTimeInterval(3600) // 1 hour from now
        let details = AccountLockDetails(
            unlockTime: unlockTime,
            reason: "Too many failed attempts",
            failedAttempts: 5,
            maxAttempts: 5
        )

        XCTAssertEqual(details.unlockTime, unlockTime)
        XCTAssertEqual(details.reason, "Too many failed attempts")
        XCTAssertEqual(details.failedAttempts, 5)
        XCTAssertEqual(details.maxAttempts, 5)
    }

    func testAccountLockDetailsTimeUntilUnlock() {
        let unlockTime = Date().addingTimeInterval(3600) // 1 hour from now
        let details = AccountLockDetails(unlockTime: unlockTime)

        guard let timeUntilUnlock = details.timeUntilUnlock else {
            XCTFail("Expected timeUntilUnlock to be non-nil")
            return
        }

        // Should be approximately 3600 seconds
        XCTAssertGreaterThan(timeUntilUnlock, 3590)
        XCTAssertLessThanOrEqual(timeUntilUnlock, 3600)
    }

    func testAccountLockDetailsTimeUntilUnlockExpired() {
        let pastTime = Date().addingTimeInterval(-3600) // 1 hour ago
        let details = AccountLockDetails(unlockTime: pastTime)

        XCTAssertNil(details.timeUntilUnlock)
    }

    func testAccountLockDetailsTimeUntilUnlockNoUnlockTime() {
        let details = AccountLockDetails()

        XCTAssertNil(details.timeUntilUnlock)
    }

    func testAccountLockDetailsEquatable() {
        let unlockTime = Date()
        let details1 = AccountLockDetails(
            unlockTime: unlockTime,
            reason: "Test",
            failedAttempts: 3,
            maxAttempts: 5
        )
        let details2 = AccountLockDetails(
            unlockTime: unlockTime,
            reason: "Test",
            failedAttempts: 3,
            maxAttempts: 5
        )
        let details3 = AccountLockDetails(
            unlockTime: unlockTime,
            reason: "Different",
            failedAttempts: 3,
            maxAttempts: 5
        )

        XCTAssertEqual(details1, details2)
        XCTAssertNotEqual(details1, details3)
    }

    // MARK: - New Error Cases Tests

    func testForbiddenError() {
        let error = AuthError.forbidden("Access denied to resource")

        XCTAssertEqual(error.errorDescription, "Access denied to resource")
        XCTAssertEqual(error.httpStatusCode, 403)
        XCTAssertFalse(error.isRecoverable)
        XCTAssertNil(error.retryDelay)
    }

    func testForbiddenErrorWithNilMessage() {
        let error = AuthError.forbidden(nil)

        XCTAssertEqual(error.errorDescription, "Access forbidden")
    }

    func testNotFoundError() {
        let error = AuthError.notFound("User not found")

        XCTAssertEqual(error.errorDescription, "User not found")
        XCTAssertEqual(error.httpStatusCode, 404)
        XCTAssertFalse(error.isRecoverable)
        XCTAssertNil(error.retryDelay)
    }

    func testNotFoundErrorWithNilMessage() {
        let error = AuthError.notFound(nil)

        XCTAssertEqual(error.errorDescription, "Resource not found")
    }

    func testConflictError() {
        let error = AuthError.conflict("Email already registered")

        XCTAssertEqual(error.errorDescription, "Email already registered")
        XCTAssertEqual(error.httpStatusCode, 409)
        XCTAssertFalse(error.isRecoverable)
        XCTAssertNil(error.retryDelay)
    }

    func testConflictErrorWithNilMessage() {
        let error = AuthError.conflict(nil)

        XCTAssertEqual(error.errorDescription, "Resource conflict")
    }

    func testUnprocessableEntityError() {
        let error = AuthError.unprocessableEntity(["Email is invalid", "Password too short"])

        XCTAssertTrue(error.errorDescription?.contains("Email is invalid") ?? false)
        XCTAssertTrue(error.errorDescription?.contains("Password too short") ?? false)
        XCTAssertEqual(error.httpStatusCode, 422)
        XCTAssertFalse(error.isRecoverable)
        XCTAssertNil(error.retryDelay)
    }

    func testAccountLockedWithDetailsError() {
        let unlockTime = Date().addingTimeInterval(3600)
        let details = AccountLockDetails(
            unlockTime: unlockTime,
            reason: "Too many failed attempts"
        )
        let error = AuthError.accountLockedWithDetails(details)

        XCTAssertTrue(error.errorDescription?.contains("locked") ?? false)
        XCTAssertTrue(error.errorDescription?.contains("Too many failed attempts") ?? false)
        XCTAssertTrue(error.isRecoverable) // Has unlock time
        XCTAssertNotNil(error.retryDelay)
    }

    func testAccountLockedWithDetailsPermanent() {
        let details = AccountLockDetails(reason: "Policy violation")
        let error = AuthError.accountLockedWithDetails(details)

        XCTAssertFalse(error.isRecoverable) // No unlock time = permanent
        XCTAssertNil(error.retryDelay)
    }

    // MARK: - HTTP Status Code Mapping Tests

    func testHttpStatusCodeForUnauthorized() {
        let error = AuthError.unauthorized
        XCTAssertEqual(error.httpStatusCode, 401)
    }

    func testHttpStatusCodeForForbidden() {
        let error = AuthError.forbidden(nil)
        XCTAssertEqual(error.httpStatusCode, 403)
    }

    func testHttpStatusCodeForNotFound() {
        let error = AuthError.notFound(nil)
        XCTAssertEqual(error.httpStatusCode, 404)
    }

    func testHttpStatusCodeForConflict() {
        let error = AuthError.conflict(nil)
        XCTAssertEqual(error.httpStatusCode, 409)
    }

    func testHttpStatusCodeForUnprocessableEntity() {
        let error = AuthError.unprocessableEntity([])
        XCTAssertEqual(error.httpStatusCode, 422)
    }

    func testHttpStatusCodeForRateLimited() {
        let error = AuthError.rateLimited(retryAfter: 60)
        XCTAssertEqual(error.httpStatusCode, 429)
    }

    func testHttpStatusCodeForServerError() {
        let error = AuthError.serverError(503, "Service unavailable")
        XCTAssertEqual(error.httpStatusCode, 503)
    }

    func testHttpStatusCodeNilForNonHttpErrors() {
        XCTAssertNil(AuthError.invalidCredentials.httpStatusCode)
        XCTAssertNil(AuthError.networkError(NSError(domain: "test", code: 0)).httpStatusCode)
        XCTAssertNil(AuthError.noToken.httpStatusCode)
        XCTAssertNil(AuthError.tokenExpired.httpStatusCode)
    }

    // MARK: - Recoverable Error Tests

    func testNetworkErrorIsRecoverable() {
        let error = AuthError.networkError(NSError(domain: "test", code: 0))
        XCTAssertTrue(error.isRecoverable)
        XCTAssertEqual(error.retryDelay, 2.0)
    }

    func testRateLimitedIsRecoverable() {
        let error = AuthError.rateLimited(retryAfter: 120)
        XCTAssertTrue(error.isRecoverable)
        XCTAssertEqual(error.retryDelay, 120)
    }

    func testServerError500sAreRecoverable() {
        let error500 = AuthError.serverError(500, nil)
        let error502 = AuthError.serverError(502, nil)
        let error503 = AuthError.serverError(503, nil)

        XCTAssertTrue(error500.isRecoverable)
        XCTAssertTrue(error502.isRecoverable)
        XCTAssertTrue(error503.isRecoverable)
        XCTAssertEqual(error500.retryDelay, 5.0)
    }

    func testServerError400sAreNotRecoverable() {
        let error400 = AuthError.serverError(400, nil)
        let error418 = AuthError.serverError(418, nil)

        XCTAssertFalse(error400.isRecoverable)
        XCTAssertFalse(error418.isRecoverable)
    }

    // MARK: - Error Description Tests

    func testAllNewErrorsHaveDescriptions() {
        let errors: [AuthError] = [
            .forbidden("test"),
            .forbidden(nil),
            .notFound("test"),
            .notFound(nil),
            .conflict("test"),
            .conflict(nil),
            .unprocessableEntity(["error1", "error2"]),
            .accountLockedWithDetails(AccountLockDetails()),
            .accountLockedWithDetails(AccountLockDetails(
                unlockTime: Date().addingTimeInterval(3600),
                reason: "test"
            ))
        ]

        for error in errors {
            XCTAssertNotNil(error.errorDescription, "Error should have description: \(error)")
            XCTAssertFalse(error.errorDescription?.isEmpty ?? true, "Error description should not be empty: \(error)")
        }
    }
}
