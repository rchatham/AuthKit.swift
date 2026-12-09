import XCTest
@testable import AuthKit

final class JWTParserTests: XCTestCase {

    // MARK: - Test JWT Tokens

    // This is a sample JWT from jwt.io with payload:
    // {"sub":"1234567890","name":"John Doe","iat":1516239022}
    // Signed with secret "your-256-bit-secret" using HS256
    let sampleJWT = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxMjM0NTY3ODkwIiwibmFtZSI6IkpvaG4gRG9lIiwiaWF0IjoxNTE2MjM5MDIyfQ.SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c"

    // JWT with expiration claim
    // Payload: {"sub":"user123","exp":1893456000,"iat":1609459200}
    // exp: 2030-01-01, iat: 2021-01-01
    let jwtWithExpiration = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c2VyMTIzIiwiZXhwIjoxODkzNDU2MDAwLCJpYXQiOjE2MDk0NTkyMDB9.placeholder"

    // JWT with all standard claims
    // Payload: {"sub":"user456","iss":"https://auth.example.com","aud":"app123","exp":1893456000,"iat":1609459200,"nbf":1609459200,"jti":"unique-id-123"}
    let jwtWithAllClaims = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c2VyNDU2IiwiaXNzIjoiaHR0cHM6Ly9hdXRoLmV4YW1wbGUuY29tIiwiYXVkIjoiYXBwMTIzIiwiZXhwIjoxODkzNDU2MDAwLCJpYXQiOjE2MDk0NTkyMDAsIm5iZiI6MTYwOTQ1OTIwMCwianRpIjoidW5pcXVlLWlkLTEyMyJ9.sig"

    // JWT with array audience
    // Payload: {"sub":"user789","aud":["app1","app2","app3"]}
    let jwtWithArrayAudience = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c2VyNzg5IiwiYXVkIjpbImFwcDEiLCJhcHAyIiwiYXBwMyJdfQ.sig"

    // MARK: - JWTParser Tests

    func testParseValidJWT() throws {
        let components = try JWTParser.parse(sampleJWT)

        XCTAssertEqual(components.algorithm, "HS256")
        XCTAssertEqual(components.type, "JWT")
        XCTAssertEqual(components.subject, "1234567890")
        XCTAssertEqual(components.claim("name", as: String.self), "John Doe")
        XCTAssertEqual(components.issuedAt, 1516239022)
    }

    func testParseJWTHeader() throws {
        let components = try JWTParser.parse(sampleJWT)

        XCTAssertEqual(components.header["alg"] as? String, "HS256")
        XCTAssertEqual(components.header["typ"] as? String, "JWT")
    }

    func testParseJWTPayload() throws {
        let components = try JWTParser.parse(sampleJWT)

        XCTAssertEqual(components.payload["sub"] as? String, "1234567890")
        XCTAssertEqual(components.payload["name"] as? String, "John Doe")
        XCTAssertEqual(components.payload["iat"] as? Int, 1516239022)
    }

    func testParseJWTSignature() throws {
        let components = try JWTParser.parse(sampleJWT)

        XCTAssertEqual(components.signature, "SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c")
        XCTAssertEqual(components.rawToken, sampleJWT)
    }

    func testParseJWTWithExpirationClaim() throws {
        let components = try JWTParser.parse(jwtWithExpiration)

        XCTAssertEqual(components.subject, "user123")
        XCTAssertEqual(components.expirationTime, 1893456000)
        XCTAssertEqual(components.issuedAt, 1609459200)

        // Check Date conversion
        let expectedExpDate = Date(timeIntervalSince1970: 1893456000)
        XCTAssertEqual(components.expirationDate, expectedExpDate)

        let expectedIatDate = Date(timeIntervalSince1970: 1609459200)
        XCTAssertEqual(components.issuedAtDate, expectedIatDate)
    }

    func testParseJWTWithAllStandardClaims() throws {
        let components = try JWTParser.parse(jwtWithAllClaims)

        XCTAssertEqual(components.subject, "user456")
        XCTAssertEqual(components.issuer, "https://auth.example.com")
        XCTAssertEqual(components.audience, ["app123"])
        XCTAssertEqual(components.expirationTime, 1893456000)
        XCTAssertEqual(components.issuedAt, 1609459200)
        XCTAssertEqual(components.notBefore, 1609459200)
        XCTAssertEqual(components.jwtId, "unique-id-123")
    }

    func testParseJWTWithArrayAudience() throws {
        let components = try JWTParser.parse(jwtWithArrayAudience)

        XCTAssertEqual(components.audience, ["app1", "app2", "app3"])
    }

    func testIsExpiredWithFutureExpiration() throws {
        let components = try JWTParser.parse(jwtWithExpiration)

        // Token expires in 2030, so should not be expired
        XCTAssertFalse(components.isExpired())
        XCTAssertFalse(components.isExpired(buffer: 3600)) // Even with 1 hour buffer
    }

    func testClaimAccessor() throws {
        let components = try JWTParser.parse(sampleJWT)

        XCTAssertEqual(components.claim("sub", as: String.self), "1234567890")
        XCTAssertEqual(components.claim("name", as: String.self), "John Doe")
        XCTAssertEqual(components.claim("iat", as: Int.self), 1516239022)
        XCTAssertNil(components.claim("nonexistent", as: String.self))
    }

    func testRequiredClaimSuccess() throws {
        let components = try JWTParser.parse(sampleJWT)

        let subject: String = try components.requiredClaim("sub")
        XCTAssertEqual(subject, "1234567890")
    }

    func testRequiredClaimMissing() throws {
        let components = try JWTParser.parse(sampleJWT)

        XCTAssertThrowsError(try components.requiredClaim("nonexistent") as String) { error in
            guard let jwtError = error as? JWTParseError else {
                XCTFail("Expected JWTParseError")
                return
            }
            if case .missingClaim(let claim) = jwtError {
                XCTAssertEqual(claim, "nonexistent")
            } else {
                XCTFail("Expected missingClaim error")
            }
        }
    }

    func testRequiredClaimWrongType() throws {
        let components = try JWTParser.parse(sampleJWT)

        XCTAssertThrowsError(try components.requiredClaim("sub") as Int) { error in
            guard let jwtError = error as? JWTParseError else {
                XCTFail("Expected JWTParseError")
                return
            }
            if case .invalidClaimType(let claim, _) = jwtError {
                XCTAssertEqual(claim, "sub")
            } else {
                XCTFail("Expected invalidClaimType error")
            }
        }
    }

    // MARK: - Error Cases

    func testParseInvalidFormatTooFewParts() {
        XCTAssertThrowsError(try JWTParser.parse("only.twoparts")) { error in
            XCTAssertEqual(error as? JWTParseError, .invalidFormat)
        }
    }

    func testParseInvalidFormatTooManyParts() {
        XCTAssertThrowsError(try JWTParser.parse("a.b.c.d")) { error in
            XCTAssertEqual(error as? JWTParseError, .invalidFormat)
        }
    }

    func testParseInvalidFormatNoParts() {
        XCTAssertThrowsError(try JWTParser.parse("nodots")) { error in
            XCTAssertEqual(error as? JWTParseError, .invalidFormat)
        }
    }

    func testParseInvalidBase64() {
        // Invalid base64 characters
        XCTAssertThrowsError(try JWTParser.parse("!!!.@@@.###")) { error in
            XCTAssertEqual(error as? JWTParseError, .invalidBase64)
        }
    }

    func testParseInvalidJSON() {
        // Valid base64 but not valid JSON
        let notJson = Data("not json".utf8).base64EncodedString()
        XCTAssertThrowsError(try JWTParser.parse("\(notJson).\(notJson).sig")) { error in
            XCTAssertEqual(error as? JWTParseError, .invalidJSON)
        }
    }

    // MARK: - Base64URL Decoding Tests

    func testDecodeBase64URLStandard() throws {
        let encoded = "SGVsbG8gV29ybGQ" // "Hello World" without padding
        let data = try JWTParser.decodeBase64URL(encoded)
        XCTAssertEqual(String(data: data, encoding: .utf8), "Hello World")
    }

    func testDecodeBase64URLWithURLSafeCharacters() throws {
        // Base64URL uses - instead of + and _ instead of /
        let encoded = "PDw_Pz4-" // "<<??>>", uses URL-safe characters
        let data = try JWTParser.decodeBase64URL(encoded)
        XCTAssertEqual(String(data: data, encoding: .utf8), "<<??>>")
    }

    func testDecodeBase64URLWithPadding() throws {
        let encoded = "SGVsbG8" // "Hello" - requires 1 padding char
        let data = try JWTParser.decodeBase64URL(encoded)
        XCTAssertEqual(String(data: data, encoding: .utf8), "Hello")
    }

    // MARK: - AuthToken+JWT Extension Tests

    func testAuthTokenParseJWT() throws {
        let token = AuthToken(accessToken: sampleJWT)

        let components = try token.parseJWT()
        XCTAssertEqual(components.subject, "1234567890")
    }

    func testAuthTokenParseJWTClaims() throws {
        let token = AuthToken(accessToken: sampleJWT)

        let claims = try token.parseJWTClaims()
        XCTAssertEqual(claims["sub"] as? String, "1234567890")
        XCTAssertEqual(claims["name"] as? String, "John Doe")
    }

    func testAuthTokenGetJWTClaim() {
        let token = AuthToken(accessToken: sampleJWT)

        XCTAssertEqual(token.getJWTClaim("sub", as: String.self), "1234567890")
        XCTAssertEqual(token.getJWTClaim("name", as: String.self), "John Doe")
        XCTAssertNil(token.getJWTClaim("nonexistent", as: String.self))
    }

    func testAuthTokenIsJWT() {
        let jwtToken = AuthToken(accessToken: sampleJWT)
        let opaqueToken = AuthToken(accessToken: "simple-opaque-token")

        XCTAssertTrue(jwtToken.isJWT)
        XCTAssertFalse(opaqueToken.isJWT)
    }

    func testAuthTokenJWTSubject() {
        let token = AuthToken(accessToken: sampleJWT)

        XCTAssertEqual(token.jwtSubject, "1234567890")
    }

    func testAuthTokenJWTIssuer() {
        let token = AuthToken(accessToken: jwtWithAllClaims)

        XCTAssertEqual(token.jwtIssuer, "https://auth.example.com")
    }

    func testAuthTokenJWTExpirationDate() {
        let token = AuthToken(accessToken: jwtWithExpiration)

        let expectedDate = Date(timeIntervalSince1970: 1893456000)
        XCTAssertEqual(token.jwtExpirationDate, expectedDate)
    }

    func testAuthTokenJWTIssuedAtDate() {
        let token = AuthToken(accessToken: jwtWithExpiration)

        let expectedDate = Date(timeIntervalSince1970: 1609459200)
        XCTAssertEqual(token.jwtIssuedAtDate, expectedDate)
    }

    func testAuthTokenJWTId() {
        let token = AuthToken(accessToken: jwtWithAllClaims)

        XCTAssertEqual(token.jwtId, "unique-id-123")
    }

    func testAuthTokenJWTAudience() {
        let singleAudToken = AuthToken(accessToken: jwtWithAllClaims)
        let arrayAudToken = AuthToken(accessToken: jwtWithArrayAudience)

        XCTAssertEqual(singleAudToken.jwtAudience, ["app123"])
        XCTAssertEqual(arrayAudToken.jwtAudience, ["app1", "app2", "app3"])
    }

    func testAuthTokenJWTAlgorithm() {
        let token = AuthToken(accessToken: sampleJWT)

        XCTAssertEqual(token.jwtAlgorithm, "HS256")
    }

    func testAuthTokenIsJWTExpired() {
        let token = AuthToken(accessToken: jwtWithExpiration)

        // Token expires in 2030
        XCTAssertFalse(token.isJWTExpired())
        XCTAssertFalse(token.isJWTExpired(buffer: 3600))
    }

    func testAuthTokenJWTTimeUntilExpiry() {
        let token = AuthToken(accessToken: jwtWithExpiration)

        // Token expires at 1893456000 (2030-01-01)
        guard let timeUntilExpiry = token.jwtTimeUntilExpiry else {
            XCTFail("Expected timeUntilExpiry to be non-nil")
            return
        }

        // Should be positive (in the future)
        XCTAssertGreaterThan(timeUntilExpiry, 0)
    }

    func testAuthTokenWithOpaqueTokenReturnsNilForJWTProperties() {
        let token = AuthToken(accessToken: "opaque-token-no-dots")

        XCTAssertNil(token.jwtSubject)
        XCTAssertNil(token.jwtIssuer)
        XCTAssertNil(token.jwtExpirationDate)
        XCTAssertNil(token.jwtIssuedAtDate)
        XCTAssertNil(token.jwtId)
        XCTAssertNil(token.jwtAudience)
        XCTAssertNil(token.jwtAlgorithm)
        XCTAssertNil(token.jwtTimeUntilExpiry)
        XCTAssertFalse(token.isJWTExpired()) // Returns false for non-JWT
    }

    // MARK: - Refresh Token JWT Tests

    func testParseRefreshTokenJWT() {
        let token = AuthToken(
            accessToken: sampleJWT,
            refreshToken: jwtWithExpiration
        )

        let refreshComponents = token.parseRefreshTokenJWT()
        XCTAssertNotNil(refreshComponents)
        XCTAssertEqual(refreshComponents?.subject, "user123")
    }

    func testParseRefreshTokenJWTWithOpaqueRefreshToken() {
        let token = AuthToken(
            accessToken: sampleJWT,
            refreshToken: "opaque-refresh-token"
        )

        XCTAssertNil(token.parseRefreshTokenJWT())
    }

    func testParseRefreshTokenJWTWithNoRefreshToken() {
        let token = AuthToken(accessToken: sampleJWT)

        XCTAssertNil(token.parseRefreshTokenJWT())
    }

    func testIsRefreshTokenJWT() {
        let jwtRefresh = AuthToken(
            accessToken: sampleJWT,
            refreshToken: jwtWithExpiration
        )
        let opaqueRefresh = AuthToken(
            accessToken: sampleJWT,
            refreshToken: "opaque-token"
        )
        let noRefresh = AuthToken(accessToken: sampleJWT)

        XCTAssertTrue(jwtRefresh.isRefreshTokenJWT)
        XCTAssertFalse(opaqueRefresh.isRefreshTokenJWT)
        XCTAssertFalse(noRefresh.isRefreshTokenJWT)
    }

    // MARK: - Error Description Tests

    func testJWTParseErrorDescriptions() {
        XCTAssertNotNil(JWTParseError.invalidFormat.errorDescription)
        XCTAssertNotNil(JWTParseError.invalidBase64.errorDescription)
        XCTAssertNotNil(JWTParseError.invalidJSON.errorDescription)
        XCTAssertNotNil(JWTParseError.missingClaim("test").errorDescription)
        XCTAssertNotNil(JWTParseError.invalidClaimType("test", expected: "String").errorDescription)

        XCTAssertTrue(JWTParseError.missingClaim("foo").errorDescription!.contains("foo"))
        XCTAssertTrue(JWTParseError.invalidClaimType("bar", expected: "Int").errorDescription!.contains("bar"))
    }
}

// MARK: - Equatable Conformance for Testing

extension JWTParseError: Equatable {
    public static func == (lhs: JWTParseError, rhs: JWTParseError) -> Bool {
        switch (lhs, rhs) {
        case (.invalidFormat, .invalidFormat),
             (.invalidBase64, .invalidBase64),
             (.invalidJSON, .invalidJSON):
            return true
        case (.missingClaim(let l), .missingClaim(let r)):
            return l == r
        case (.invalidClaimType(let lClaim, let lExpected), .invalidClaimType(let rClaim, let rExpected)):
            return lClaim == rClaim && lExpected == rExpected
        default:
            return false
        }
    }
}
