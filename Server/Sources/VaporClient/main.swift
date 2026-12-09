import AuthKit
import Foundation

// MARK: - Models

struct User: Codable {
    let id: UUID
    let email: String
    let name: String
    let isAdmin: Bool
    let isEmailVerified: Bool
    let createdAt: Date?
}

struct APIResponse: Codable {
    let message: String
    let user_id: UUID
    let timestamp: Date
}

// MARK: - Client Example

@main
struct VaporClientApp {
    static func main() async throws {
        print("🔐 AuthKit + Vapor Client Example")
        print("==================================")

        // Configure AuthKit for the Vapor server using test server configuration
        let config = try AuthConfig(
            baseURL: URL(string: "http://127.0.0.1:8080")!,
            endpoints: TestServerConfiguration.endpoints,
            responseMapping: TestServerConfiguration.responseMapping
        )

        let authClient = AuthClient(config: config)

        print("\n1️⃣ Attempting to login...")

        do {
            // Login with test credentials
            let credentials = AuthCredentials(
                username: "user@example.com",
                password: "password123"
            )

            let token = try await authClient.login(credentials: credentials)
            print("✅ Login successful!")
            print("   Token: \(String(token.accessToken.prefix(20)))...")
            print("   Token Type: \(token.tokenType)")

            print("\n2️⃣ Validating token...")
            let isValid = try await authClient.validateToken(token)
            print("✅ Token validation: \(isValid ? "Valid" : "Invalid")")

            print("\n3️⃣ Making authenticated API requests...")

            // Get user profile
            let profileData = try await makeAuthenticatedRequest(
                url: "http://127.0.0.1:8080/api/profile",
                token: token.accessToken,
                method: "GET"
            )

            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            
            if let user = try? decoder.decode(User.self, from: profileData) {
                print("✅ Profile retrieved:")
                print("   Name: \(user.name)")
                print("   Email: \(user.email)")
                print("   ID: \(user.id)")
                print("   Admin: \(user.isAdmin)")
                print("   Email Verified: \(user.isEmailVerified)")
            }

            // Get protected data
            let dataResponse = try await makeAuthenticatedRequest(
                url: "http://127.0.0.1:8080/api/data",
                token: token.accessToken,
                method: "GET"
            )

            if let apiResponse = try? decoder.decode(APIResponse.self, from: dataResponse) {
                print("✅ Protected data retrieved:")
                print("   Message: \(apiResponse.message)")
                print("   User ID: \(apiResponse.user_id)")
                print("   Timestamp: \(apiResponse.timestamp)")
            }

            // Create data with POST request
            let createResponse = try await makeAuthenticatedRequest(
                url: "http://127.0.0.1:8080/api/data",
                token: token.accessToken,
                method: "POST"
            )

            if let apiResponse = try? decoder.decode(APIResponse.self, from: createResponse) {
                print("✅ Data created:")
                print("   Message: \(apiResponse.message)")
                print("   User ID: \(apiResponse.user_id)")
                print("   Timestamp: \(apiResponse.timestamp)")
            }

            print("\n🎉 All requests completed successfully!")

        } catch {
            print("❌ Error: \(error)")

            if let authError = error as? AuthError {
                switch authError {
                case .invalidCredentials:
                    print("   Invalid email or password")
                case .networkError(let underlying):
                    print("   Network error: \(underlying.localizedDescription)")
                case .invalidResponse:
                    print("   Invalid response from server")
                case .tokenExpired:
                    print("   Token has expired")
                case .noToken:
                    print("   No authentication token available")
                case .unauthorized:
                    print("   Unauthorized access")
                case .serverError(let code, let message):
                    print("   Server error (\(code)): \(message ?? "Unknown")")
                case .invalidURL:
                    print("   Invalid URL")
                case .decodingError(let err):
                    print("   Decoding error: \(err.localizedDescription)")
                case .unknown(let err):
                    print("   Unknown error: \(err.localizedDescription)")
                case .refreshNotSupported:
                    print("   Token refresh not supported")
                case .validationError(let message):
                    print("   Validation error: \(message)")
                case .accountLocked(let unlockTime):
                    if let time = unlockTime {
                        print("   Account locked until: \(time)")
                    } else {
                        print("   Account locked")
                    }
                case .rateLimited(let retryAfter):
                    print("   Rate limited. Retry after: \(retryAfter) seconds")
                case .emailNotVerified:
                    print("   Email not verified")
                case .passwordExpired:
                    print("   Password expired")
                case .insufficientPermissions:
                    print("   Insufficient permissions")
                case .configurationError(let message):
                    print("   Configuration error: \(message)")
                case .accountLockedWithDetails(let details):
                    print("   Account locked: \(details.reason ?? "Unknown reason")")
                    if let unlockTime = details.unlockTime {
                        print("   Unlock time: \(unlockTime)")
                    }
                case .forbidden(let message):
                    print("   Forbidden: \(message ?? "Access denied")")
                case .notFound(let message):
                    print("   Not found: \(message ?? "Resource not found")")
                case .conflict(let message):
                    print("   Conflict: \(message ?? "Resource conflict")")
                case .unprocessableEntity(let errors):
                    print("   Unprocessable entity: \(errors.joined(separator: ", "))")
                }
            }
        }

        print("\n💡 To test this example:")
        print("   1. Run the Vapor server: swift run vapor-server")
        print("   2. In another terminal, run: swift run vapor-client")
        print("\n📝 New features available:")
        print("   - JWT-based authentication")
        print("   - Email verification required for full access")
        print("   - Admin user support")
        print("   - Rate limiting on authentication endpoints")
        print("   - Account lockout after failed attempts")
    }

    private static func makeAuthenticatedRequest(
        url: String,
        token: String,
        method: String,
        body: Data? = nil
    ) async throws -> Data {
        guard let requestUrl = URL(string: url) else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: requestUrl)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        if let body = body {
            request.httpBody = body
        }

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }

        guard httpResponse.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }

        return data
    }
}