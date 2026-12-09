# Getting Started with AuthKit

A step-by-step guide to using AuthKit.swift in real-world applications, from simple testing to production deployment.

## 🚀 How You Should Use AuthKit - Step by Step Guide

### **1. 🎯 Start with Understanding (CLI Testing)**

The CLI tool is the fastest way to understand AuthKit's capabilities and test your auth server:

```bash
# Navigate to CLI tool
cd Examples/AuthCLI

# Set up environment
export AUTH_SERVER_URL="https://auth.reidchatham.com/api"

# Run the interactive CLI
swift run authcli
```

**What you'll see:**
```
🔐 AuthKit CLI Tool - Configuration
✅ Using AUTH_SERVER_URL from environment
✅ Using Ruby auth server endpoints (default)

🔐 AuthKit CLI Tool
Type 'help' for available commands or 'quit' to exit

authcli> help
Available commands:
  login     - Login with username and password
  register  - Register a new user account
  refresh   - Refresh the current token
  validate  - Validate/verify the current token
  profile   - Get user profile information
  users     - List all users (admin only)
  logout    - Logout and invalidate token
  status    - Show current authentication status
  help      - Show this help message
  quit      - Exit the application

authcli> register
Enter username: my_test_user
Enter email: test@example.com
Enter password: MySecurePass123!
🔄 Registering...
✅ Registration successful!

authcli> status
✅ Authenticated
   Access Token: eyJhbGciOiJIUzI1NiI...
   Token Type: Bearer

authcli> profile
🔄 Fetching profile...
✅ Profile retrieved successfully!
   ID: 123
   Username: my_test_user
   Email: test@example.com
   Is Admin: false

authcli> logout
🔄 Logging out...
✅ Logout successful!
```

### **2. 📱 iOS App Integration (Most Common Use Case)**

Here's how you'd integrate AuthKit into a real iOS app:

#### **Step 1: Basic Setup**
```swift
// In your App.swift file
import SwiftUI
import AuthKit

@main
struct MyApp: App {
    @StateObject private var authManager = AuthManager(
        client: AuthClient(config: AuthConfig(
            baseURL: URL(string: "https://auth.reidchatham.com/api")!,
            endpoints: .rubyServer  // For Ruby servers
        ))
    )
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(authManager)
        }
    }
}
```

#### **Step 2: Create Your Auth Flow**
```swift
// ContentView.swift - Main app coordinator
struct ContentView: View {
    @EnvironmentObject var authManager: AuthManager
    
    var body: some View {
        Group {
            switch authManager.authState {
            case .unauthenticated:
                LoginView()
            case .loading:
                ProgressView("Authenticating...")
            case .authenticated:
                MainAppView()  // Your app's main interface
            }
        }
        .task {
            // This automatically loads any saved authentication
            await authManager.loadSavedAuth()
        }
    }
}
```

#### **Step 3: Build Your Login Screen**
```swift
struct LoginView: View {
    @EnvironmentObject var authManager: AuthManager
    @State private var username = ""
    @State private var password = ""
    @State private var email = ""
    @State private var isRegistering = false
    @State private var errorMessage: String?
    
    var body: some View {
        VStack(spacing: 20) {
            Text(isRegistering ? "Create Account" : "Welcome Back")
                .font(.largeTitle)
                .fontWeight(.bold)
            
            // Input fields
            TextField("Username", text: $username)
                .textFieldStyle(.roundedBorder)
                .autocapitalization(.none)
            
            if isRegistering {
                TextField("Email", text: $email)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.emailAddress)
            }
            
            SecureField("Password", text: $password)
                .textFieldStyle(.roundedBorder)
            
            if let errorMessage = errorMessage {
                Text(errorMessage)
                    .foregroundColor(.red)
                    .font(.caption)
            }
            
            // Action button
            Button(isRegistering ? "Create Account" : "Sign In") {
                Task {
                    await authenticate()
                }
            }
            .frame(maxWidth: .infinity)
            .foregroundColor(.white)
            .padding()
            .background(Color.blue)
            .cornerRadius(10)
            .disabled(username.isEmpty || password.isEmpty || (isRegistering && email.isEmpty))
            
            // Toggle between login/register
            Button(isRegistering ? "Have an account? Sign In" : "Need an account? Sign Up") {
                isRegistering.toggle()
                errorMessage = nil
            }
            .font(.caption)
        }
        .padding()
    }
    
    private func authenticate() async {
        errorMessage = nil
        
        do {
            if isRegistering {
                let registration = AuthRegistration(
                    username: username,
                    email: email,
                    password: password
                )
                try await authManager.register(registration: registration)
            } else {
                let credentials = AuthCredentials(
                    username: username,
                    password: password
                )
                try await authManager.login(credentials: credentials)
            }
        } catch {
            await MainActor.run {
                errorMessage = error.localizedDescription
            }
        }
    }
}
```

#### **Step 4: Create Your Main App View**
```swift
struct MainAppView: View {
    @EnvironmentObject var authManager: AuthManager
    
    var body: some View {
        TabView {
            HomeView()
                .tabItem {
                    Image(systemName: "house")
                    Text("Home")
                }
            
            ProfileView()
                .tabItem {
                    Image(systemName: "person")
                    Text("Profile")
                }
            
            if authManager.userProfile?.isAdmin == true {
                AdminView()
                    .tabItem {
                        Image(systemName: "gear")
                        Text("Admin")
                    }
            }
        }
    }
}

struct ProfileView: View {
    @EnvironmentObject var authManager: AuthManager
    
    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                if let profile = authManager.userProfile {
                    Image(systemName: "person.circle.fill")
                        .font(.system(size: 80))
                        .foregroundColor(.blue)
                    
                    Text(profile.username)
                        .font(.title)
                        .fontWeight(.semibold)
                    
                    Text(profile.email)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    
                    if profile.isAdmin {
                        Label("Administrator", systemImage: "crown.fill")
                            .foregroundColor(.orange)
                            .font(.caption)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .background(Color.orange.opacity(0.1))
                            .cornerRadius(8)
                    }
                }
                
                Spacer()
                
                Button("Sign Out") {
                    Task {
                        await authManager.logout()
                    }
                }
                .foregroundColor(.red)
                .padding()
                .frame(maxWidth: .infinity)
                .background(Color.red.opacity(0.1))
                .cornerRadius(10)
            }
            .padding()
            .navigationTitle("Profile")
        }
    }
}
```

### **3. 🖥️ macOS App (Same Code!)**

The beauty of AuthKit is that the **exact same code** works for macOS! Just change your target platform in Xcode.

```swift
// macOS-specific adjustments (optional)
#if os(macOS)
struct LoginView: View {
    // Same code as iOS, but you might want to adjust:
    // - Window sizing
    // - Keyboard shortcuts
    // - Menu bar integration
    
    var body: some View {
        // Identical SwiftUI code works on macOS
        VStack(spacing: 20) {
            // ... same login form
        }
        .frame(minWidth: 400, minHeight: 500) // macOS window sizing
        .padding()
    }
}
#endif
```

### **4. 🌐 Server-Side Swift Integration**

If you're building a backend service that needs to validate tokens:

```swift
// Package.swift
let package = Package(
    name: "MyBackend",
    dependencies: [
        .package(url: "https://github.com/vapor/vapor.git", from: "4.0.0"),
        .package(path: "../AuthKit.swift"), // Path to AuthKit
    ],
    targets: [
        .executableTarget(
            name: "MyBackend",
            dependencies: [
                .product(name: "Vapor", package: "vapor"),
                .product(name: "AuthKit", package: "AuthKit.swift"),
            ]
        ),
    ]
)

// configure.swift
import Vapor
import AuthKit

func configure(_ app: Application) throws {
    // Configure your auth client to validate against the auth server
    app.authClient = AuthClient(config: AuthConfig(
        baseURL: URL(string: "https://auth.reidchatham.com/api")!,
        endpoints: .rubyServer
    ))
    
    try routes(app)
}

// Extensions for Vapor
extension Application {
    private struct AuthClientKey: StorageKey {
        typealias Value = AuthClient
    }
    
    var authClient: AuthClient {
        get { storage[AuthClientKey.self]! }
        set { storage[AuthClientKey.self] = newValue }
    }
}

// routes.swift
import Vapor
import AuthKit

struct LoginRequest: Content {
    let username: String
    let password: String
}

struct ProtectedData: Content {
    let message: String
    let userId: Int
    let timestamp: Date
}

func routes(_ app: Application) throws {
    // Public endpoint - proxy to auth server
    app.post("login") { req -> AuthToken in
        let loginData = try req.content.decode(LoginRequest.self)
        let credentials = AuthCredentials(
            username: loginData.username,
            password: loginData.password
        )
        
        return try await req.application.authClient.login(credentials: credentials)
    }
    
    // Protected endpoints
    let protected = app.grouped(AuthMiddleware())
    
    protected.get("protected-data") { req -> ProtectedData in
        let token = try req.requireToken()
        let profile = try await req.application.authClient.getProfile(token: token)
        
        return ProtectedData(
            message: "This is protected data for \(profile.username)!",
            userId: profile.id,
            timestamp: Date()
        )
    }
    
    protected.get("admin-only") { req -> String in
        let token = try req.requireToken()
        let profile = try await req.application.authClient.getProfile(token: token)
        
        guard profile.isAdmin else {
            throw Abort(.forbidden, reason: "Admin access required")
        }
        
        return "Admin-only content"
    }
}

// Auth Middleware
struct AuthMiddleware: AsyncMiddleware {
    func respond(to request: Request, chainingTo next: AsyncResponder) async throws -> Response {
        guard let authorization = request.headers["Authorization"].first,
              authorization.hasPrefix("Bearer ") else {
            throw Abort(.unauthorized, reason: "Missing authorization header")
        }
        
        let tokenString = String(authorization.dropFirst(7))
        let token = AuthToken(accessToken: tokenString)
        
        let isValid = try await request.application.authClient.validateToken(token)
        guard isValid else {
            throw Abort(.unauthorized, reason: "Invalid token")
        }
        
        request.auth.login(token)
        return try await next.respond(to: request)
    }
}

extension Request {
    func requireToken() throws -> AuthToken {
        guard let token = auth.get(AuthToken.self) else {
            throw Abort(.unauthorized)
        }
        return token
    }
}
```

### **5. 🧪 Testing Your Integration**

Create tests to make sure everything works:

```swift
// MyAppTests.swift
import XCTest
@testable import MyApp
import AuthKit

class AuthIntegrationTests: XCTestCase {
    var authClient: AuthClient!
    
    override func setUp() {
        super.setUp()
        
        let config = AuthConfig(
            baseURL: URL(string: "https://auth.reidchatham.com/api")!,
            endpoints: .rubyServer
        )
        authClient = AuthClient(config: config)
    }
    
    func testCompleteAuthFlow() async throws {
        // Test with unique credentials
        let timestamp = Int(Date().timeIntervalSince1970)
        let registration = AuthRegistration(
            username: "test_\(timestamp)",
            email: "test_\(timestamp)@example.com",
            password: "TestPassword123!"
        )
        
        // Test the full flow
        let token = try await authClient.register(registration: registration)
        XCTAssertFalse(token.accessToken.isEmpty)
        
        let profile = try await authClient.getProfile(token: token)
        XCTAssertEqual(profile.username, registration.username)
        
        let isValid = try await authClient.validateToken(token)
        XCTAssertTrue(isValid)
        
        try await authClient.logout(token: token)
        
        print("✅ Complete auth flow test passed!")
    }
    
    func testErrorHandling() async {
        let invalidCredentials = AuthCredentials(
            username: "invalid_user",
            password: "wrong_password"
        )
        
        do {
            _ = try await authClient.login(credentials: invalidCredentials)
            XCTFail("Expected login to fail")
        } catch AuthError.unauthorized {
            // Expected
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
    
    func testTokenValidation() async throws {
        let invalidToken = AuthToken(accessToken: "invalid_token")
        let isValid = try await authClient.validateToken(invalidToken)
        XCTAssertFalse(isValid)
    }
}
```

## **🎯 Real-World Usage Scenarios**

### **Scenario A: Building a Social App**

```swift
// Your main app view after authentication
struct SocialAppMainView: View {
    @EnvironmentObject var authManager: AuthManager
    @State private var posts: [Post] = []
    @State private var isLoading = false
    
    var body: some View {
        NavigationView {
            List {
                if isLoading {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                } else {
                    ForEach(posts) { post in
                        PostView(post: post)
                    }
                }
            }
            .navigationTitle("Feed")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Profile") {
                        // Show profile
                    }
                }
            }
            .refreshable {
                await loadPosts()
            }
        }
        .task {
            await loadPosts()
        }
    }
    
    private func loadPosts() async {
        guard let token = authManager.currentToken else { return }
        
        isLoading = true
        defer { isLoading = false }
        
        do {
            // Use the token to make authenticated API calls
            // Your API endpoints would validate the token with the auth server
            let response = try await URLSession.shared.data(from: URL(string: "https://your-api.com/posts")!, delegate: nil)
            // Parse and update posts
        } catch {
            print("Failed to load posts: \(error)")
        }
    }
}

struct Post: Identifiable, Codable {
    let id: Int
    let content: String
    let author: String
    let timestamp: Date
}

struct PostView: View {
    let post: Post
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(post.author)
                    .font(.headline)
                Spacer()
                Text(post.timestamp, style: .relative)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Text(post.content)
                .font(.body)
        }
        .padding(.vertical, 4)
    }
}
```

### **Scenario B: Enterprise App with Admin Features**

```swift
struct AdminDashboard: View {
    @EnvironmentObject var authManager: AuthManager
    @State private var users: [UserProfile] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    
    var body: some View {
        NavigationView {
            VStack {
                if isLoading {
                    ProgressView("Loading users...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(users, id: \.id) { user in
                        UserRowView(user: user)
                    }
                }
                
                if let errorMessage = errorMessage {
                    Text(errorMessage)
                        .foregroundColor(.red)
                        .padding()
                }
            }
            .navigationTitle("User Management")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Refresh") {
                        Task { await loadUsers() }
                    }
                }
            }
        }
        .task {
            await loadUsers()
        }
    }
    
    private func loadUsers() async {
        guard let token = authManager.currentToken,
              let profile = authManager.userProfile,
              profile.isAdmin else { 
            errorMessage = "Admin access required"
            return 
        }
        
        isLoading = true
        errorMessage = nil
        
        do {
            users = try await authManager.client.listUsers(token: token)
        } catch {
            errorMessage = "Failed to load users: \(error.localizedDescription)"
        }
        
        isLoading = false
    }
}

struct UserRowView: View {
    let user: UserProfile
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(user.username)
                        .font(.headline)
                    
                    if user.isAdmin {
                        Image(systemName: "crown.fill")
                            .foregroundColor(.orange)
                            .font(.caption)
                    }
                }
                
                Text(user.email)
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                if let createdAt = user.createdAt {
                    Text("Created: \(formatDate(createdAt))")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            
            Spacer()
            
            VStack {
                Text("ID: \(user.id)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
    
    private func formatDate(_ dateString: String) -> String {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: dateString) {
            let displayFormatter = DateFormatter()
            displayFormatter.dateStyle = .short
            return displayFormatter.string(from: date)
        }
        return dateString
    }
}
```

### **Scenario C: React Native Integration**

If you have a React Native frontend but want to use the same auth server:

```javascript
// AuthService.js - Use the same API endpoints as AuthKit
const API_BASE = 'https://auth.reidchatham.com/api';

export class AuthService {
  constructor() {
    this.token = null;
  }

  async login(username, password) {
    const response = await fetch(`${API_BASE}/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ username, password })
    });
    
    if (response.ok) {
      const data = await response.json();
      // Ruby server returns: { "token": "...", "user_id": 123 }
      this.token = data.token;
      return data;
    }
    
    const errorData = await response.json();
    throw new Error(errorData.error || 'Login failed');
  }
  
  async register(username, email, password) {
    const response = await fetch(`${API_BASE}/register`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ username, email, password })
    });
    
    if (response.ok) {
      const data = await response.json();
      this.token = data.token;
      return data;
    }
    
    const errorData = await response.json();
    throw new Error(errorData.error || 'Registration failed');
  }
  
  async getProfile() {
    if (!this.token) throw new Error('Not authenticated');

    const response = await fetch(`${API_BASE}/profile`, {
      headers: { 'Authorization': `Bearer ${this.token}` }
    });
    
    if (response.ok) {
      return await response.json();
    }
    
    throw new Error('Failed to get profile');
  }
  
  async validateToken() {
    if (!this.token) return false;

    try {
      const response = await fetch(`${API_BASE}/verify`, {
        headers: { 'Authorization': `Bearer ${this.token}` }
      });
      
      if (response.ok) {
        const data = await response.json();
        // Ruby server returns: { "valid": true, "user_id": 123 }
        return data.valid;
      }
      return false;
    } catch {
      return false;
    }
  }
  
  async logout() {
    if (!this.token) return;

    try {
      await fetch(`${API_BASE}/logout`, {
        method: 'POST',
        headers: { 'Authorization': `Bearer ${this.token}` }
      });
    } finally {
      this.token = null;
    }
  }
}

// Usage in React Native component
import React, { useState, useEffect } from 'react';
import { View, Text, TextInput, TouchableOpacity, Alert } from 'react-native';
import { AuthService } from './AuthService';

const authService = new AuthService();

export default function LoginScreen({ onLogin }) {
  const [username, setUsername] = useState('');
  const [password, setPassword] = useState('');
  const [isLoading, setIsLoading] = useState(false);

  const handleLogin = async () => {
    setIsLoading(true);
    try {
      const result = await authService.login(username, password);
      onLogin(result);
    } catch (error) {
      Alert.alert('Login Failed', error.message);
    } finally {
      setIsLoading(false);
    }
  };

  return (
    <View style={{ padding: 20 }}>
      <TextInput
        placeholder="Username"
        value={username}
        onChangeText={setUsername}
        autoCapitalize="none"
        style={{ borderWidth: 1, padding: 10, marginBottom: 10 }}
      />
      <TextInput
        placeholder="Password"
        value={password}
        onChangeText={setPassword}
        secureTextEntry
        style={{ borderWidth: 1, padding: 10, marginBottom: 20 }}
      />
      <TouchableOpacity
        onPress={handleLogin}
        disabled={isLoading || !username || !password}
        style={{
          backgroundColor: '#007AFF',
          padding: 15,
          borderRadius: 5,
          opacity: (isLoading || !username || !password) ? 0.5 : 1
        }}
      >
        <Text style={{ color: 'white', textAlign: 'center' }}>
          {isLoading ? 'Signing In...' : 'Sign In'}
        </Text>
      </TouchableOpacity>
    </View>
  );
}
```

## **💡 Best Practices & Tips**

### **1. Start Simple**
- Begin with the CLI tool to understand the API
- Use the provided SwiftUI example as a starting point
- Don't try to implement everything at once

### **2. Handle Errors Gracefully**
```swift
// Good error handling pattern
do {
    try await authManager.login(credentials: credentials)
} catch AuthError.unauthorized {
    showError("Invalid username or password")
} catch AuthError.serverError(let code, let message) {
    switch code {
    case 422:
        showError("Please check your information and try again")
    case 423:
        showError("Account temporarily locked due to too many failed attempts")
    case 429:
        showError("Too many requests. Please wait and try again")
    default:
        showError("Server error: \(message ?? "Unknown error")")
    }
} catch AuthError.networkError {
    showError("Please check your internet connection and try again")
} catch {
    showError("Something went wrong. Please try again.")
}

func showError(_ message: String) {
    // Show user-friendly error message
    // Could be an alert, toast, or inline message
}
```

### **3. Test Early and Often**
- Use the integration tests to verify your setup
- Test with the CLI tool first
- Run tests against the live server
- Test error scenarios (network failures, invalid credentials)

### **4. Security Considerations**
- AuthKit automatically uses Keychain for secure token storage
- Always use HTTPS for your auth server
- The library handles token validation automatically
- Don't log tokens in production builds

### **5. Server Compatibility**
- Use `.rubyServer` endpoints for Ruby/Rails servers
- Use `.default` endpoints for standard OAuth servers
- The library automatically handles different response formats
- Test with your specific server implementation

### **6. User Experience**
- Show loading states during authentication
- Provide clear error messages
- Remember user authentication across app launches
- Handle token expiration gracefully

### **7. Performance Optimization**
- AuthKit automatically caches tokens
- Token validation is lightweight
- Use the auth state to avoid unnecessary API calls
- Profile data is cached after initial load

## **🚨 Common Pitfalls to Avoid**

### **1. Not Handling Token Expiration**
```swift
// ❌ Bad: Not checking if token is still valid
func makeAPICall() async {
    guard let token = authManager.currentToken else { return }
    // Use token directly without validation
}

// ✅ Good: Check token validity first
func makeAPICall() async {
    guard let token = authManager.currentToken else { return }
    
    // AuthKit automatically validates and refreshes if needed
    let isValid = try await authManager.client.validateToken(token)
    if !isValid {
        await authManager.logout()
        return
    }
    
    // Now use the token
}
```

### **2. Hardcoding Server URLs**
```swift
// ❌ Bad: Hardcoded production URL
let config = AuthConfig(
    baseURL: URL(string: "https://prod-auth.myapp.com/api")!,
    endpoints: .rubyServer
)

// ✅ Good: Use environment-based configuration
let baseURL: URL = {
    #if DEBUG
    return URL(string: "https://dev-auth.myapp.com/api")!
    #else
    return URL(string: "https://prod-auth.myapp.com/api")!
    #endif
}()

let config = AuthConfig(baseURL: baseURL, endpoints: .rubyServer)
```

### **3. Not Testing Error Scenarios**
```swift
// ✅ Good: Test various error conditions
func testErrorHandling() async {
    // Test network errors
    // Test invalid credentials
    // Test server errors
    // Test token expiration
    // Test rate limiting
}
```

## **🔧 Advanced Features**

Once you're comfortable with the basics, explore these powerful features:

### **JWT Token Management**

AuthKit includes built-in JWT parsing - no external dependencies needed:

```swift
// Check if your token is a JWT and extract claims
if let token = authManager.currentToken, token.isJWT {
    // Get user info without an API call
    if let userId = token.jwtSubject {
        print("User ID: \(userId)")
    }

    // Check expiration locally (avoids unnecessary API calls)
    if token.isJWTExpired(buffer: 300) {  // 5-minute buffer
        print("Token expires soon, refreshing...")
        try await authManager.refreshToken()
    }

    // Extract custom claims from your JWT
    if let roles: [String] = token.getJWTClaim("roles", as: [String].self) {
        updateUIForRoles(roles)
    }

    // Get full JWT components
    let components = try token.parseJWT()
    print("Issuer: \(components.issuer ?? "unknown")")
    print("Expires: \(components.expirationDate ?? Date())")
}
```

### **Convenience Request Methods**

Make authenticated API calls with simple one-liners:

```swift
// After logging in, make authenticated requests easily:

// GET request
struct User: Codable {
    let id: Int
    let name: String
}
let user: User = try await authManager.get("/users/me")

// POST request
struct CreatePost: Codable {
    let title: String
    let content: String
}
struct Post: Codable {
    let id: Int
    let title: String
}
let newPost = CreatePost(title: "Hello", content: "World")
let post: Post = try await authManager.post("/posts", body: newPost)

// PUT, PATCH, DELETE
let updated: Post = try await authManager.put("/posts/\(id)", body: updateData)
let patched: Post = try await authManager.patch("/posts/\(id)", body: patchData)
let result: DeleteResponse = try await authManager.delete("/posts/\(id)")

// Complex requests with the builder pattern
let searchResults: SearchResponse = try await authManager
    .authenticatedRequest("/api/search")
    .method(.post)
    .header("X-Request-ID", UUID().uuidString)
    .body(searchRequest)
    .execute()
```

### **Custom Response Mapping**

Configure AuthKit to work with any API response format:

```swift
// Your API returns a non-standard format:
// {
//   "data": {
//     "credentials": {
//       "access": "jwt_token_here",
//       "refresh": "refresh_token_here"
//     }
//   }
// }

let mapping = ResponseMappingConfiguration(
    accessTokenPath: "data.credentials.access",
    refreshTokenPath: "data.credentials.refresh",
    expiresInPath: "data.credentials.ttl"
)

let config = AuthConfig(
    baseURL: URL(string: "https://api.example.com")!,
    endpoints: .default,
    responseMapping: mapping
)

// AuthKit now correctly extracts tokens from your nested response
let client = AuthClient(config: config)
```

### **Enhanced Error Handling**

Handle specific HTTP errors with detailed information:

```swift
do {
    try await authManager.login(credentials: credentials)
} catch AuthError.forbidden(let message) {
    // 403 - Access denied
    showError("Access denied: \(message ?? "No permission")")

} catch AuthError.notFound(let message) {
    // 404 - Resource not found
    showError("Not found: \(message ?? "Resource missing")")

} catch AuthError.conflict(let message) {
    // 409 - Resource conflict (e.g., email already registered)
    showError("Conflict: \(message ?? "Already exists")")

} catch AuthError.unprocessableEntity(let errors) {
    // 422 - Validation errors with field-level details
    showValidationErrors(errors)

} catch AuthError.rateLimited(let retryAfter) {
    // 429 - Rate limited with retry delay
    showError("Too many requests. Try again in \(Int(retryAfter)) seconds")

} catch AuthError.accountLockedWithDetails(let details) {
    // Account locked with detailed information
    var message = "Account locked"
    if let reason = details.reason {
        message += ": \(reason)"
    }
    if let timeUntilUnlock = details.timeUntilUnlock {
        message += "\nTry again in \(Int(timeUntilUnlock / 60)) minutes"
    }
    showError(message)

} catch let error as AuthError {
    // Check error properties for smart handling
    if error.isRecoverable, let delay = error.retryDelay {
        // Auto-retry after delay
        try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
        // Retry operation...
    }

    // Log HTTP status if available
    if let status = error.httpStatusCode {
        print("HTTP \(status): \(error.localizedDescription)")
    }

} catch {
    showError("Unexpected error: \(error.localizedDescription)")
}
```

### **URLProtocol Integration**

Automatically authenticate all URLSession requests:

```swift
// Register AuthKit's URLProtocol
URLProtocol.registerClass(AuthURLProtocol.self)

// Configure it with your auth manager
AuthURLProtocol.configure(
    authManager: authManager,
    protectedHosts: ["api.example.com", "cdn.example.com"]
)

// Now ALL URLSession requests to protected hosts are automatically authenticated
// No need to manually add Authorization headers!
let (data, _) = try await URLSession.shared.data(from: protectedURL)
```

## **🎯 Next Steps**

1. **Try the CLI Tool** - Get familiar with the API
2. **Run the SwiftUI Example** - See a complete implementation
3. **Build Your First Integration** - Start with a simple login flow
4. **Add Error Handling** - Make your app robust
5. **Explore Advanced Features** - JWT parsing, convenience methods, response mapping
6. **Test Thoroughly** - Use the provided test patterns
7. **Deploy Confidently** - Follow the security best practices

This step-by-step approach will get you up and running quickly while teaching you the patterns for more complex integrations!