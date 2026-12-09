import XCTest
@testable import AuthKitServer

final class JWTSecretPolicyTests: XCTestCase {
    private let validSecret = "a-strong-jwt-secret-0123456789abcdef0123456789"
    private let policy = JWTSecretPolicy.standard

    private func resolve(_ rawValue: String?, _ environment: String) throws -> JWTSecretResolution {
        try policy.resolve(
            rawValue: rawValue, environmentName: environment, isDevelopment: environment == "development")
    }

    // MARK: - Enforcement outside development

    func testMissingOrBlankSecretIsRejectedOutsideDevelopment() {
        let cases: [(String, String?)] = [
            ("production", nil), ("testing", nil), ("staging", nil),
            ("production", ""), ("production", "   "), ("production", "\n\t"),
        ]
        for (environment, rawValue) in cases {
            XCTAssertThrowsError(try resolve(rawValue, environment)) { error in
                XCTAssertEqual(error as? JWTSecretError, .missingOrBlank(environment: environment))
            }
        }
    }

    func testPlaceholderSecretIsRejectedOutsideDevelopment() {
        let placeholders = [
            "development-secret-change-in-production", "change-me", "your-secret-here",
            "your-shared-secret-with-auth-server", "secret", "supersecret",
            "your-256-bit-secret-key-for-development-only",
            // Defaults that shipped in AuthKit's own compose file and setup guide.
            "your-secret-key-here-change-in-production",
            "your-secure-production-jwt-secret-minimum-32-chars",
        ]
        for placeholder in placeholders {
            XCTAssertThrowsError(try resolve(placeholder, "production"), placeholder) { error in
                XCTAssertEqual(error as? JWTSecretError, .placeholder(environment: "production"))
            }
        }
    }

    func testPlaceholderCheckIgnoresCaseAndSurroundingWhitespace() {
        for placeholder in ["CHANGE-ME", "  Development-Secret-Change-In-Production\n"] {
            XCTAssertThrowsError(try resolve(placeholder, "production"), placeholder) { error in
                XCTAssertEqual(error as? JWTSecretError, .placeholder(environment: "production"))
            }
        }
    }

    func testLongPlaceholdersAreCaughtDespitePassingTheLengthCheck() {
        for placeholder in JWTSecretPolicy.knownPlaceholders where placeholder.count >= policy.minimumLength {
            XCTAssertThrowsError(try resolve(placeholder, "production"), placeholder) { error in
                XCTAssertEqual(error as? JWTSecretError, .placeholder(environment: "production"))
            }
        }
        XCTAssertTrue(JWTSecretPolicy.knownPlaceholders.contains { $0.count >= policy.minimumLength })
    }

    func testWeakSecretIsRejectedOutsideDevelopment() {
        XCTAssertThrowsError(try resolve("short-secret", "production")) { error in
            XCTAssertEqual(error as? JWTSecretError, .tooWeak(environment: "production", minimumLength: 32))
        }
    }

    func testLengthBoundary() throws {
        let exactlyMinimum = String(repeating: "k", count: 32)
        let oneShort = String(repeating: "k", count: 31)

        XCTAssertNil(try resolve(exactlyMinimum, "production").warning)
        XCTAssertThrowsError(try resolve(oneShort, "production"))
    }

    func testStrongSecretIsAcceptedOutsideDevelopment() throws {
        let resolution = try resolve("  \(validSecret)\n", "production")

        XCTAssertEqual(resolution.secret, validSecret)
        XCTAssertNil(resolution.warning)
        XCTAssertFalse(resolution.usedDevelopmentFallback)
    }

    // MARK: - Development tolerance

    func testMissingOrBlankSecretFallsBackInDevelopmentWithAWarning() throws {
        for rawValue in [nil, "", "  "] as [String?] {
            let resolution = try resolve(rawValue, "development")

            XCTAssertEqual(resolution.secret, policy.developmentFallback)
            XCTAssertNotNil(resolution.warning)
            XCTAssertTrue(resolution.usedDevelopmentFallback)
        }
    }

    func testPlaceholderAndWeakSecretsAreToleratedInDevelopmentWithAWarning() throws {
        for rawValue in ["change-me", "short-secret"] {
            let resolution = try resolve(rawValue, "development")

            XCTAssertEqual(resolution.secret, rawValue)
            XCTAssertNotNil(resolution.warning)
            XCTAssertFalse(resolution.usedDevelopmentFallback)
        }
    }

    func testStrongSecretProducesNoWarningInDevelopment() throws {
        let resolution = try resolve(validSecret, "development")

        XCTAssertEqual(resolution.secret, validSecret)
        XCTAssertNil(resolution.warning)
    }

    // MARK: - Secrets never leak

    func testErrorsAndWarningsNeverContainTheSecret() throws {
        let marker = "leak-marker-1234"
        XCTAssertThrowsError(try resolve(marker, "production")) { error in
            XCTAssertFalse(error.localizedDescription.contains(marker))
            XCTAssertFalse(String(describing: error).contains(marker))
        }
        let warning = try XCTUnwrap(try resolve(marker, "development").warning)
        XCTAssertFalse(warning.contains(marker))

        let custom = JWTSecretPolicy(additionalPlaceholders: ["Company-Default-Secret-Do-Not-Use-0001"])
        XCTAssertThrowsError(
            try custom.resolve(
                rawValue: "company-default-secret-do-not-use-0001",
                environmentName: "production", isDevelopment: false)
        ) { error in
            XCTAssertEqual(error as? JWTSecretError, .placeholder(environment: "production"))
            XCTAssertFalse(error.localizedDescription.lowercased().contains("company-default"))
        }
    }

    // MARK: - Custom policy

    func testCustomMinimumLengthAndFallback() throws {
        let strict = JWTSecretPolicy(minimumLength: 64, developmentFallback: "local-only")

        XCTAssertThrowsError(
            try strict.resolve(rawValue: validSecret, environmentName: "production", isDevelopment: false)
        ) { error in
            XCTAssertEqual(error as? JWTSecretError, .tooWeak(environment: "production", minimumLength: 64))
        }
        XCTAssertEqual(
            try strict.resolve(rawValue: nil, environmentName: "development", isDevelopment: true).secret,
            "local-only")
    }
}
