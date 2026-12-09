import XCTest
@testable import AuthKit

/// Performance benchmarks for critical authentication operations
///
/// These tests measure the performance of key operations to:
/// - Track performance regressions over time
/// - Identify optimization opportunities
/// - Ensure acceptable performance under load
///
/// Run with: swift test --filter PerformanceBenchmarks
@available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
final class PerformanceBenchmarks: XCTestCase {

    // MARK: - AuthToken Creation Benchmarks

    /// Benchmark token object creation
    func testTokenCreationPerformance() throws {
        measure {
            for _ in 1...1000 {
                _ = AuthToken(
                    accessToken: "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.test",
                    refreshToken: "refresh_token_value",
                    tokenType: "Bearer",
                    expiresIn: 3600
                )
            }
        }
    }

    /// Benchmark token initialization with minimal data
    func testMinimalTokenCreationPerformance() throws {
        measure {
            for _ in 1...1000 {
                _ = AuthToken(accessToken: "test-token")
            }
        }
    }

    // MARK: - JWT Parsing Benchmarks

    /// Benchmark JWT token parsing
    func testJWTParsingPerformance() throws {
        // Real JWT token with header, payload, and signature
        let jwtToken = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxMjM0NTY3ODkwIiwibmFtZSI6IkpvaG4gRG9lIiwiaWF0IjoxNTE2MjM5MDIyLCJleHAiOjE3MzY3MTU2MDB9.SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c"
        let token = AuthToken(accessToken: jwtToken)

        measure {
            for _ in 1...100 {
                // Parse JWT and extract claims
                _ = try? token.parseJWT()

                // Extract common claims
                _ = token.jwtSubject
                _ = token.jwtIssuer
                _ = token.jwtAudience
                _ = token.jwtExpirationDate
                _ = token.jwtIssuedAtDate
            }
        }
    }

    /// Benchmark JWT validation checks
    func testJWTValidationPerformance() throws {
        let jwtToken = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxMjM0NTY3ODkwIiwibmFtZSI6IkpvaG4gRG9lIiwiaWF0IjoxNTE2MjM5MDIyLCJleHAiOjE3MzY3MTU2MDB9.SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c"
        let token = AuthToken(accessToken: jwtToken)

        measure {
            for _ in 1...100 {
                // Check if token is JWT
                _ = token.isJWT

                // Check expiration
                _ = token.isJWTExpired()

                // Get algorithm
                _ = token.jwtAlgorithm
            }
        }
    }

    // MARK: - Network Client Benchmarks

    /// Benchmark network request encoding/decoding
    func testNetworkEncodingDecodingPerformance() throws {
        let credentials = AuthCredentials(username: "test@example.com", password: "password123")

        measure {
            // Encode request
            let encoder = JSONEncoder()
            _ = try? encoder.encode(credentials)

            // Decode response
            let responseJSON = """
            {
                "access_token": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9",
                "refresh_token": "refresh_token_value",
                "token_type": "Bearer",
                "expires_in": 3600
            }
            """.data(using: .utf8)!

            let decoder = JSONDecoder()
            _ = try? decoder.decode(AuthToken.self, from: responseJSON)
        }
    }

    // MARK: - Response Mapping Benchmarks

    /// Benchmark response mapping configuration creation
    func testResponseMappingCreationPerformance() throws {
        measure {
            for _ in 1...1000 {
                _ = ResponseMappingConfiguration(
                    login: LoginResponseMapping(
                        tokenPath: "data.user.token",
                        refreshTokenPath: "data.user.refreshToken",
                        tokenTypePath: "data.user.type",
                        userIdPath: "data.user.id",
                        userEmailPath: "data.user.email"
                    ),
                    tokenRefresh: TokenRefreshMapping(
                        tokenPath: "data.token",
                        refreshTokenPath: "data.refresh_token"
                    )
                )
            }
        }
    }

    /// Benchmark predefined mapping access
    func testPredefinedMappingPerformance() throws {
        measure {
            for _ in 1...1000 {
                _ = ResponseMappingConfiguration.standardOAuth
                _ = ResponseMappingConfiguration.nestedData
            }
        }
    }
}
