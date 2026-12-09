import Foundation
import AuthKit

print("AuthKit Example - Command Line Test")
print("===================================")

// Test AuthConfig creation
let config = AuthConfig(
    baseURL: URL(string: "https://example.com")!,
    endpoints: .default
)
print("✓ AuthConfig created successfully")
print("  Base URL: \(config.baseURL)")
print("  Login endpoint: \(config.endpoints.login)")

// Test AuthCredentials creation
let credentials = AuthCredentials(username: "test@example.com", password: "password123")
print("✓ AuthCredentials created successfully")
print("  Username: \(credentials.username)")

// Test AuthRegistration creation
let registration = AuthRegistration(
    username: "testuser",
    email: "test@example.com", 
    password: "password123",
    firstName: "Test",
    lastName: "User"
)
print("✓ AuthRegistration created successfully")
print("  Username: \(registration.username)")
print("  Email: \(registration.email)")

// Test AuthToken creation
let token = AuthToken(
    accessToken: "test_access_token",
    refreshToken: "test_refresh_token",
    tokenType: "Bearer",
    expiresIn: 3600
)
print("✓ AuthToken created successfully")
print("  Token type: \(token.tokenType)")
print("  Is expired: \(token.isExpired)")
print("  Authorization header: \(token.authorizationHeader)")

// Test AuthClient creation
let client = AuthClient(config: config)
print("✓ AuthClient created successfully")

// Test KeychainTokenStorage
let storage = KeychainTokenStorage()
print("✓ KeychainTokenStorage created successfully")

// Test AuthManager creation
let authManager = AuthManager(client: client, storage: storage)
print("✓ AuthManager created successfully")
print("  Is authenticated: \(authManager.isAuthenticated)")

print("\n🎉 All AuthKit components initialized successfully!")
print("   The example demonstrates basic functionality without network calls.")
print("   For full UI testing, integrate the SwiftUI views into an Xcode project.")