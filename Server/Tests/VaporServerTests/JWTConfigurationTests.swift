@testable import VaporServer
import XCTVapor

/// Startup enforcement of the JWT secret policy.
final class JWTConfigurationTests: XCTestCase {
    private func configure(_ environment: Environment, rawSecret: String?) async throws {
        let app = try await Application.make(environment)
        do {
            try await app.configureJWT(rawSecret: rawSecret)
        } catch {
            try await app.asyncShutdown()
            throw error
        }
        try await app.asyncShutdown()
    }

    private func assertRejected(
        _ environment: Environment,
        rawSecret: String?,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        do {
            try await configure(environment, rawSecret: rawSecret)
            XCTFail("Expected startup to be refused", file: file, line: line)
        } catch let abort as Abort {
            XCTAssertEqual(abort.status, .internalServerError, file: file, line: line)
            XCTAssertTrue(abort.reason.contains("JWT_SECRET"), file: file, line: line)
            if let rawSecret, !rawSecret.trimmingCharacters(in: .whitespaces).isEmpty {
                XCTAssertFalse(abort.reason.contains(rawSecret), "The secret leaked", file: file, line: line)
            }
        } catch {
            XCTFail("Expected Abort, got \(error)", file: file, line: line)
        }
    }

    func testMissingSecretIsRefusedOutsideDevelopment() async {
        await assertRejected(.production, rawSecret: nil)
        await assertRejected(.testing, rawSecret: nil)
        await assertRejected(.custom(name: "staging"), rawSecret: nil)
        await assertRejected(.production, rawSecret: "   ")
    }

    func testPlaceholderAndWeakSecretsAreRefusedOutsideDevelopment() async {
        await assertRejected(.production, rawSecret: "your-256-bit-secret-key-for-development-only")
        await assertRejected(.production, rawSecret: "development-secret-change-in-production")
        await assertRejected(.custom(name: "staging"), rawSecret: "short-secret")
    }

    func testStrongSecretIsAcceptedEverywhere() async throws {
        for environment in [Environment.production, .testing, .development, .custom(name: "staging")] {
            try await configure(environment, rawSecret: TestHelpers.testJWTSecret)
        }
    }

    func testDevelopmentStartsWithoutASecretOrWithALongPlaceholder() async throws {
        try await configure(.development, rawSecret: nil)
        try await configure(.development, rawSecret: "your-256-bit-secret-key-for-development-only")
    }

    func testSecretTooShortToSignWithIsRefusedEvenInDevelopment() async {
        // The policy alone would only warn here, but HMAC-SHA256 needs 32 bytes.
        await assertRejected(.development, rawSecret: "short-secret")
        await assertRejected(.development, rawSecret: "change-me")
    }

    func testTokensSignedAfterConfigurationVerify() async throws {
        let app = try await TestHelpers.configureTestApp()
        let payload = JWTPayload(
            subject: .init(value: "user"),
            expiration: .init(value: Date().addingTimeInterval(60)),
            issuedAt: .init(value: Date()),
            userID: UUID(),
            email: "user@example.com",
            isAdmin: false
        )
        let token = try await app.jwt.keys.sign(payload)
        let verified = try await app.jwt.keys.verify(token, as: JWTPayload.self)
        XCTAssertEqual(verified.email, "user@example.com")
        try await app.asyncShutdown()
    }
}
