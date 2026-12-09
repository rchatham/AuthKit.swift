import XCTest
@testable import AuthKit

@available(iOS 13.0, macOS 10.15, *)
final class ResponseMappingTests: XCTestCase {

    // MARK: - ResponseParser Tests

    func testSimplePathExtraction() {
        let json: [String: Any] = [
            "token": "abc123",
            "user_id": 42,
            "email": "user@example.com"
        ]

        XCTAssertEqual(ResponseParser.extractString(path: "token", from: json), "abc123")
        XCTAssertEqual(ResponseParser.extractInt(path: "user_id", from: json), 42)
        XCTAssertEqual(ResponseParser.extractString(path: "email", from: json), "user@example.com")
    }

    func testNestedPathExtraction() {
        let json: [String: Any] = [
            "data": [
                "token": "xyz789",
                "user": [
                    "id": 100,
                    "email": "test@example.com"
                ]
            ]
        ]

        XCTAssertEqual(ResponseParser.extractString(path: "data.token", from: json), "xyz789")
        XCTAssertEqual(ResponseParser.extractInt(path: "data.user.id", from: json), 100)
        XCTAssertEqual(ResponseParser.extractString(path: "data.user.email", from: json), "test@example.com")
    }

    func testDeepNestedPathExtraction() {
        let json: [String: Any] = [
            "response": [
                "data": [
                    "authentication": [
                        "token": "deep_token",
                        "expires_in": 3600
                    ]
                ]
            ]
        ]

        XCTAssertEqual(ResponseParser.extractString(path: "response.data.authentication.token", from: json), "deep_token")
        XCTAssertEqual(ResponseParser.extractInt(path: "response.data.authentication.expires_in", from: json), 3600)
    }

    func testMissingPathReturnsNil() {
        let json: [String: Any] = [
            "token": "abc123"
        ]

        XCTAssertNil(ResponseParser.extractString(path: "missing_key", from: json))
        XCTAssertNil(ResponseParser.extractString(path: "data.token", from: json))
        XCTAssertNil(ResponseParser.extractInt(path: "user.id", from: json))
    }

    func testTypedExtraction() {
        let json: [String: Any] = [
            "string_value": "hello",
            "int_value": 42,
            "double_value": 3.14,
            "bool_value": true,
            "dict_value": ["nested": "value"]
        ]

        XCTAssertEqual(ResponseParser.extractString(path: "string_value", from: json), "hello")
        XCTAssertEqual(ResponseParser.extractInt(path: "int_value", from: json), 42)
        XCTAssertEqual(ResponseParser.extractDouble(path: "double_value", from: json), 3.14)
        XCTAssertEqual(ResponseParser.extractBool(path: "bool_value", from: json), true)

        let dict = ResponseParser.extractDictionary(path: "dict_value", from: json)
        XCTAssertNotNil(dict)
        XCTAssertEqual(dict?["nested"] as? String, "value")
    }

    // MARK: - AuthToken Parsing Tests

    func testParseAuthTokenWithLoginMapping() {
        let json: [String: Any] = [
            "data": [
                "jwt_token": "my_access_token",
                "refresh": "my_refresh_token",
                "expires": 7200.0,
                "user": [
                    "id": 123
                ]
            ]
        ]

        let mapping = LoginResponseMapping(
            tokenPath: "data.jwt_token",
            refreshTokenPath: "data.refresh",
            expiresInPath: "data.expires",
            userIdPath: "data.user.id"
        )

        let token = ResponseParser.parseAuthToken(from: json, using: mapping)

        XCTAssertNotNil(token)
        XCTAssertEqual(token?.accessToken, "my_access_token")
        XCTAssertEqual(token?.refreshToken, "my_refresh_token")
        XCTAssertEqual(token?.tokenType, "Bearer")
        XCTAssertEqual(token?.expiresIn, 7200.0)
    }

    func testParseAuthTokenWithMissingTokenReturnsNil() {
        let json: [String: Any] = [
            "user_id": 42
        ]

        let mapping = LoginResponseMapping(
            tokenPath: "access_token"
        )

        let token = ResponseParser.parseAuthToken(from: json, using: mapping)
        XCTAssertNil(token)
    }

    func testParseAuthTokenWithOptionalFields() {
        let json: [String: Any] = [
            "token": "my_token"
            // No refresh token, no expires_in
        ]

        let mapping = LoginResponseMapping(
            tokenPath: "token",
            refreshTokenPath: "refresh_token", // This path doesn't exist
            expiresInPath: "expires_in" // This path doesn't exist
        )

        let token = ResponseParser.parseAuthToken(from: json, using: mapping)

        XCTAssertNotNil(token)
        XCTAssertEqual(token?.accessToken, "my_token")
        XCTAssertNil(token?.refreshToken)
        XCTAssertNil(token?.expiresIn)
    }

    func testParseUserIdFromResponse() {
        let json: [String: Any] = [
            "data": [
                "user": [
                    "id": 999
                ]
            ]
        ]

        let mapping = LoginResponseMapping(
            tokenPath: "token",
            userIdPath: "data.user.id"
        )

        let userId = ResponseParser.parseUserId(from: json, using: mapping)
        XCTAssertEqual(userId, 999)
    }

    func testParseUserObjectFromResponse() {
        let json: [String: Any] = [
            "data": [
                "user": [
                    "id": 999,
                    "email": "user@example.com",
                    "name": "Test User"
                ]
            ]
        ]

        let mapping = LoginResponseMapping(
            tokenPath: "token",
            userObjectPath: "data.user"
        )

        let userObject = ResponseParser.parseUserObject(from: json, using: mapping)

        XCTAssertNotNil(userObject)
        XCTAssertEqual(userObject?["id"] as? Int, 999)
        XCTAssertEqual(userObject?["email"] as? String, "user@example.com")
        XCTAssertEqual(userObject?["name"] as? String, "Test User")
    }

    // MARK: - Token Refresh Mapping Tests

    func testParseTokenRefreshResponse() {
        let json: [String: Any] = [
            "new_token": "refreshed_access_token",
            "new_refresh": "refreshed_refresh_token"
        ]

        let mapping = TokenRefreshMapping(
            tokenPath: "new_token",
            refreshTokenPath: "new_refresh"
        )

        let token = ResponseParser.parseAuthToken(from: json, using: mapping)

        XCTAssertNotNil(token)
        XCTAssertEqual(token?.accessToken, "refreshed_access_token")
        XCTAssertEqual(token?.refreshToken, "refreshed_refresh_token")
    }

    // MARK: - Fallback Parsing Tests

    func testFallbackParsingWithStandardOAuthFormat() {
        let json: [String: Any] = [
            "access_token": "standard_token",
            "refresh_token": "standard_refresh",
            "token_type": "Bearer",
            "expires_in": 3600.0
        ]

        let token = ResponseParser.parseAuthTokenWithFallback(from: json, using: nil)

        XCTAssertNotNil(token)
        XCTAssertEqual(token?.accessToken, "standard_token")
        XCTAssertEqual(token?.refreshToken, "standard_refresh")
        XCTAssertEqual(token?.tokenType, "Bearer")
        XCTAssertEqual(token?.expiresIn, 3600.0)
    }

    func testFallbackParsingWithAlternativeFieldNames() {
        let json: [String: Any] = [
            "jwt": "jwt_token_value",
            "refresh": "refresh_value"
        ]

        let token = ResponseParser.parseAuthTokenWithFallback(from: json, using: nil)

        XCTAssertNotNil(token)
        XCTAssertEqual(token?.accessToken, "jwt_token_value")
        XCTAssertEqual(token?.refreshToken, "refresh_value")
    }

    func testFallbackParsingWithNoTokenReturnsNil() {
        let json: [String: Any] = [
            "user_id": 42
        ]

        let token = ResponseParser.parseAuthTokenWithFallback(from: json, using: nil)
        XCTAssertNil(token)
    }

    // MARK: - Predefined Mapping Configurations Tests

    func testStandardOAuthMapping() {
        let mapping = ResponseMappingConfiguration.standardOAuth

        XCTAssertNotNil(mapping.login)
        XCTAssertEqual(mapping.login?.tokenPath, "access_token")
        XCTAssertEqual(mapping.login?.refreshTokenPath, "refresh_token")
        XCTAssertEqual(mapping.authHeaderFormat, "Bearer {token}")
    }

    func testTestServerMapping() {
        let mapping = TestServerConfiguration.responseMapping

        XCTAssertNotNil(mapping.login)
        XCTAssertEqual(mapping.login?.tokenPath, "token")
        XCTAssertEqual(mapping.login?.userIdPath, "user_id")
    }

    func testNestedDataMapping() {
        let mapping = ResponseMappingConfiguration.nestedData

        XCTAssertNotNil(mapping.login)
        XCTAssertEqual(mapping.login?.tokenPath, "data.token")
        XCTAssertEqual(mapping.login?.userIdPath, "data.user.id")
        XCTAssertEqual(mapping.login?.userEmailPath, "data.user.email")
    }

    // MARK: - Real-World API Examples

    func testCustomAPIResponseFormat() {
        // Example: An API that returns nested data with custom field names
        let json: [String: Any] = [
            "status": "success",
            "payload": [
                "authentication": [
                    "access": "custom_access_token",
                    "renewal": "custom_refresh_token",
                    "validity": 7200.0  // Must be Double for TimeInterval
                ],
                "account": [
                    "user_id": 555,
                    "user_email": "custom@example.com"
                ]
            ]
        ]

        let mapping = LoginResponseMapping(
            tokenPath: "payload.authentication.access",
            refreshTokenPath: "payload.authentication.renewal",
            expiresInPath: "payload.authentication.validity",
            userIdPath: "payload.account.user_id",
            userEmailPath: "payload.account.user_email"
        )

        let token = ResponseParser.parseAuthToken(from: json, using: mapping)

        XCTAssertNotNil(token)
        XCTAssertEqual(token?.accessToken, "custom_access_token")
        XCTAssertEqual(token?.refreshToken, "custom_refresh_token")
        XCTAssertEqual(token?.expiresIn, 7200)

        let userId = ResponseParser.parseUserId(from: json, using: mapping)
        XCTAssertEqual(userId, 555)
    }
}
