import Foundation

/// Protocol for adapting different response formats to AuthKit types
public protocol ResponseAdapter {
    func adaptToken(_ data: Data) throws -> AuthToken
    func adaptValidation(_ data: Data) throws -> Bool
    func adaptUserProfile(_ data: Data) throws -> UserProfile
    func adaptUserList(_ data: Data) throws -> [UserProfile]
}

/// Adapter that handles both Ruby server and OAuth response formats
public class DualFormatResponseAdapter: ResponseAdapter {

    public init() {}

    public func adaptToken(_ data: Data) throws -> AuthToken {
        // Try Ruby format first: {"token": "...", "user_id": 123}
        do {
            let response = try JSONDecoder().decode(RubyTokenResponse.self, from: data)
            return AuthToken(
                accessToken: response.token,
                refreshToken: nil,
                tokenType: "Bearer",
                expiresIn: nil,
                scope: nil
            )
        } catch {
            // Fall back to standard OAuth format: {"access_token": "...", "refresh_token": "..."}
            let response = try JSONDecoder().decode(StandardTokenResponse.self, from: data)
            return AuthToken(
                accessToken: response.accessToken,
                refreshToken: response.refreshToken,
                tokenType: response.tokenType ?? "Bearer",
                expiresIn: response.expiresIn,
                scope: response.scope
            )
        }
    }

    public func adaptValidation(_ data: Data) throws -> Bool {
        // Try Ruby format first: {"valid": true, "user_id": 123}
        do {
            let response = try JSONDecoder().decode(RubyValidationResponse.self, from: data)
            return response.valid
        } catch {
            // Fall back to empty response (standard OAuth - empty response means valid)
            if data.isEmpty {
                return true
            }

            // Try to decode as empty JSON object
            do {
                _ = try JSONDecoder().decode(EmptyResponse.self, from: data)
                return true
            } catch {
                // If we can't decode anything, assume invalid
                return false
            }
        }
    }

    public func adaptUserProfile(_ data: Data) throws -> UserProfile {
        // UserProfile format is consistent across servers
        return try JSONDecoder().decode(UserProfile.self, from: data)
    }

    public func adaptUserList(_ data: Data) throws -> [UserProfile] {
        // Try wrapped format first: {"users": [...]}
        do {
            let response = try JSONDecoder().decode(UserListResponse.self, from: data)
            return response.users
        } catch {
            // Fall back to direct array format: [...]
            return try JSONDecoder().decode([UserProfile].self, from: data)
        }
    }
}

// MARK: - Response Models

private struct RubyTokenResponse: Codable {
    let token: String
    let userId: Int?

    private enum CodingKeys: String, CodingKey {
        case token
        case userId = "user_id"
    }
}

private struct StandardTokenResponse: Codable {
    let accessToken: String
    let refreshToken: String?
    let tokenType: String?
    let expiresIn: TimeInterval?
    let scope: String?

    private enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
        case scope
    }
}

private struct RubyValidationResponse: Codable {
    let valid: Bool
    let userId: Int?

    private enum CodingKeys: String, CodingKey {
        case valid
        case userId = "user_id"
    }
}

private struct UserListResponse: Codable {
    let users: [UserProfile]
}

private struct EmptyResponse: Codable {}

