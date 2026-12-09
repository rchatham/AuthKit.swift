import XCTest
@testable import AuthKitServer

final class TokenGeneratorTests: XCTestCase {
    func testGenerateTokenLength() {
        let generator = TokenGenerator()
        let token = generator.generateToken(byteCount: 32)
        XCTAssertEqual(token.count, 64) // 32 bytes = 64 hex chars
    }

    func testGenerateTokenIsHex() {
        let generator = TokenGenerator()
        let token = generator.generateToken()
        let hexChars = CharacterSet(charactersIn: "0123456789abcdef")
        XCTAssertTrue(token.unicodeScalars.allSatisfy { hexChars.contains($0) })
    }

    func testTokensAreUnique() {
        let generator = TokenGenerator()
        let tokens = (0..<100).map { _ in generator.generateToken() }
        XCTAssertEqual(Set(tokens).count, 100)
    }

    func testCustomByteCount() {
        let generator = TokenGenerator()
        XCTAssertEqual(generator.generateToken(byteCount: 16).count, 32)
        XCTAssertEqual(generator.generateToken(byteCount: 64).count, 128)
    }

    func testRefreshToken() {
        let generator = TokenGenerator()
        let token = generator.generateRefreshToken()
        XCTAssertEqual(token.count, 64)
    }

    func testVerificationToken() {
        let generator = TokenGenerator()
        let token = generator.generateVerificationToken()
        XCTAssertEqual(token.count, 64)
    }

    func testPasswordResetToken() {
        let generator = TokenGenerator()
        let token = generator.generatePasswordResetToken()
        XCTAssertEqual(token.count, 64)
    }
}

final class PasswordValidatorTests: XCTestCase {
    func testMinLengthValidation() {
        let validator = PasswordValidator(minLength: 8)
        XCTAssertFalse(validator.isValid("short"))
        XCTAssertTrue(validator.isValid("longenough"))
    }

    func testMaxLengthValidation() {
        let validator = PasswordValidator(maxLength: 10)
        XCTAssertTrue(validator.isValid("1234567890"))
        XCTAssertFalse(validator.isValid("12345678901"))
    }

    func testUppercaseRequirement() {
        let validator = PasswordValidator(minLength: 1, requireUppercase: true)
        XCTAssertFalse(validator.isValid("lowercase"))
        XCTAssertTrue(validator.isValid("hasUppercase"))
    }

    func testLowercaseRequirement() {
        let validator = PasswordValidator(minLength: 1, requireLowercase: true)
        XCTAssertFalse(validator.isValid("UPPERCASE"))
        XCTAssertTrue(validator.isValid("hasLowercase"))
    }

    func testDigitRequirement() {
        let validator = PasswordValidator(minLength: 1, requireDigit: true)
        XCTAssertFalse(validator.isValid("nodigits"))
        XCTAssertTrue(validator.isValid("has1digit"))
    }

    func testSpecialCharRequirement() {
        let validator = PasswordValidator(minLength: 1, requireSpecialChar: true)
        XCTAssertFalse(validator.isValid("nospecial"))
        XCTAssertTrue(validator.isValid("has@special"))
    }

    func testValidationResultErrors() {
        let validator = PasswordValidator(
            minLength: 8,
            requireUppercase: true,
            requireDigit: true
        )
        let result = validator.validate("short")
        XCTAssertFalse(result.isValid)
        XCTAssertEqual(result.errors.count, 3)
    }

    func testDefaultValidator() {
        let validator = PasswordValidator.default
        XCTAssertEqual(validator.minLength, 8)
        XCTAssertFalse(validator.isValid("1234567"))
        XCTAssertTrue(validator.isValid("12345678"))
    }

    func testStrictValidator() {
        let validator = PasswordValidator.strict
        XCTAssertEqual(validator.minLength, 12)
        XCTAssertTrue(validator.requireUppercase)
        XCTAssertTrue(validator.requireLowercase)
        XCTAssertTrue(validator.requireDigit)
        XCTAssertTrue(validator.requireSpecialChar)
    }
}

final class AccountLockoutTests: XCTestCase {
    func testShouldLock() {
        let lockout = AccountLockout(maxFailedAttempts: 5)
        XCTAssertFalse(lockout.shouldLock(failedAttempts: 4))
        XCTAssertTrue(lockout.shouldLock(failedAttempts: 5))
        XCTAssertTrue(lockout.shouldLock(failedAttempts: 6))
    }

    func testIsLocked() {
        let lockout = AccountLockout()
        XCTAssertFalse(lockout.isLocked(lockedUntil: nil))
        XCTAssertFalse(lockout.isLocked(lockedUntil: Date().addingTimeInterval(-60)))
        XCTAssertTrue(lockout.isLocked(lockedUntil: Date().addingTimeInterval(60)))
    }

    func testLockoutExpiresAt() {
        let lockout = AccountLockout(lockoutDuration: 1800) // 30 min
        let now = Date()
        let expires = lockout.lockoutExpiresAt(from: now)
        XCTAssertEqual(expires.timeIntervalSince(now), 1800, accuracy: 1)
    }

    func testRemainingLockoutTime() {
        let lockout = AccountLockout()
        XCTAssertEqual(lockout.remainingLockoutTime(lockedUntil: nil), 0)
        XCTAssertEqual(lockout.remainingLockoutTime(lockedUntil: Date().addingTimeInterval(-60)), 0)
        XCTAssertGreaterThan(lockout.remainingLockoutTime(lockedUntil: Date().addingTimeInterval(60)), 50)
    }

    func testDefaultLockout() {
        let lockout = AccountLockout.default
        XCTAssertEqual(lockout.maxFailedAttempts, 5)
        XCTAssertEqual(lockout.lockoutDuration, 30 * 60)
    }

    func testStrictLockout() {
        let lockout = AccountLockout.strict
        XCTAssertEqual(lockout.maxFailedAttempts, 3)
        XCTAssertEqual(lockout.lockoutDuration, 60 * 60)
    }
}

final class AuthServerConfigTests: XCTestCase {
    func testDefaultConfig() {
        let config = AuthServerConfig.default
        XCTAssertEqual(config.accessTokenLifetime, 15 * 60)
        XCTAssertEqual(config.refreshTokenLifetime, 30 * 24 * 60 * 60)
        XCTAssertEqual(config.emailVerificationTokenLifetime, 24 * 60 * 60)
        XCTAssertEqual(config.passwordResetTokenLifetime, 60 * 60)
        XCTAssertFalse(config.rotateRefreshTokens)
    }

    func testStrictConfig() {
        let config = AuthServerConfig.strict
        XCTAssertEqual(config.accessTokenLifetime, 5 * 60)
        XCTAssertTrue(config.rotateRefreshTokens)
    }

    func testAccessTokenLifetimeSeconds() {
        let config = AuthServerConfig(accessTokenLifetime: 900)
        XCTAssertEqual(config.accessTokenLifetimeSeconds, 900)
    }

    func testRefreshTokenExpiresAt() {
        let config = AuthServerConfig(refreshTokenLifetime: 3600)
        let now = Date()
        let expires = config.refreshTokenExpiresAt(from: now)
        XCTAssertEqual(expires.timeIntervalSince(now), 3600, accuracy: 1)
    }
}

final class AuthResponsesTests: XCTestCase {
    func testTokenResponseCoding() throws {
        let response = TokenResponse(
            accessToken: "abc123",
            tokenType: "Bearer",
            expiresIn: 900,
            refreshToken: "refresh123"
        )

        let encoder = JSONEncoder()
        let data = try encoder.encode(response)
        let json = String(data: data, encoding: .utf8)!

        XCTAssertTrue(json.contains("\"access_token\""))
        XCTAssertTrue(json.contains("\"token_type\""))
        XCTAssertTrue(json.contains("\"expires_in\""))
        XCTAssertTrue(json.contains("\"refresh_token\""))
    }

    func testLoginResponseCoding() throws {
        let response = LoginResponse(
            token: "jwt123",
            userId: "user-uuid",
            refreshToken: "refresh123"
        )

        let encoder = JSONEncoder()
        let data = try encoder.encode(response)
        let json = String(data: data, encoding: .utf8)!

        XCTAssertTrue(json.contains("\"user_id\""))
        XCTAssertTrue(json.contains("\"refresh_token\""))
    }

    func testTokenPayloadExpired() {
        let expiredPayload = TokenPayload(
            userId: "123",
            issuedAt: Date().addingTimeInterval(-3600),
            expiresAt: Date().addingTimeInterval(-60)
        )
        XCTAssertTrue(expiredPayload.isExpired)

        let validPayload = TokenPayload(
            userId: "123",
            issuedAt: Date(),
            expiresAt: Date().addingTimeInterval(3600)
        )
        XCTAssertFalse(validPayload.isExpired)
    }
}
