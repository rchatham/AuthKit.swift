import Foundation
import AuthKit

// This demonstrates how an app using AuthKit would implement its own API services
class ProfileService {
    private let baseURL: URL
    
    init(baseURL: URL) {
        self.baseURL = baseURL
    }
    
    func getProfile(token: AuthToken) async throws -> UserProfile {
        guard let url = URL(string: "/profile", relativeTo: baseURL) else {
            throw ProfileError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token.accessToken)", forHTTPHeaderField: "Authorization")
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw ProfileError.invalidResponse
        }
        
        guard httpResponse.statusCode == 200 else {
            if httpResponse.statusCode == 401 {
                throw ProfileError.unauthorized
            }
            throw ProfileError.serverError(httpResponse.statusCode)
        }
        
        do {
            return try JSONDecoder().decode(UserProfile.self, from: data)
        } catch {
            throw ProfileError.decodingError(error)
        }
    }
    
    func listUsers(token: AuthToken) async throws -> [UserProfile] {
        guard let url = URL(string: "/admin/users", relativeTo: baseURL) else {
            throw ProfileError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token.accessToken)", forHTTPHeaderField: "Authorization")
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw ProfileError.invalidResponse
        }
        
        guard httpResponse.statusCode == 200 else {
            if httpResponse.statusCode == 401 {
                throw ProfileError.unauthorized
            }
            if httpResponse.statusCode == 403 {
                throw ProfileError.forbidden
            }
            throw ProfileError.serverError(httpResponse.statusCode)
        }
        
        do {
            let userList = try JSONDecoder().decode(UserList.self, from: data)
            return userList.users
        } catch {
            throw ProfileError.decodingError(error)
        }
    }
}

enum ProfileError: LocalizedError {
    case invalidURL
    case invalidResponse
    case unauthorized
    case forbidden
    case serverError(Int)
    case decodingError(Error)
    
    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid URL"
        case .invalidResponse:
            return "Invalid response"
        case .unauthorized:
            return "Unauthorized - please log in again"
        case .forbidden:
            return "Access forbidden - admin privileges required"
        case .serverError(let code):
            return "Server error: \(code)"
        case .decodingError(let error):
            return "Failed to decode response: \(error.localizedDescription)"
        }
    }
}