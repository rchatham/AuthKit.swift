# AuthKit Usage Examples

Practical examples of how to use AuthKit.swift in real-world scenarios.

## Example 1: Command Line Testing (Easiest Start)

The CLI tool is the quickest way to test AuthKit functionality:

```bash
cd Examples/AuthCLI
export AUTH_SERVER_URL="https://auth.reidchatham.com/api"
swift run AuthCLI
```

**Interactive Session:**
```
🔐 AuthKit CLI Tool - Configuration
========================================
✅ Using AUTH_SERVER_URL from environment: https://auth.reidchatham.com/api
✅ Using Ruby auth server endpoints (default)

🔐 AuthKit CLI Tool
Type 'help' for available commands or 'quit' to exit

authcli> register
Enter username: demo_user_2024
Enter email: demo@example.com
Enter password: DemoPass123!
Enter first name (optional): Demo
Enter last name (optional): User
🔄 Registering...
✅ Registration successful!

authcli> status
✅ Authenticated
   Access Token: eyJhbGciOiJIUzI1NiI...
   Token Type: Bearer

authcli> profile
🔄 Fetching profile...
✅ Profile retrieved successfully!
   ID: 6
   Username: demo_user_2024
   Email: demo@example.com
   Is Admin: false

authcli> validate
🔄 Validating token...
✅ Token is valid

authcli> logout
🔄 Logging out...
✅ Logout successful!

authcli> quit
👋 Goodbye!
```

## Example 2: Simple Swift Script

Create a quick Swift script to test basic operations:

```swift
// File: test_auth.swift
import Foundation
import AuthKit

@main
struct AuthTest {
    static func main() async {
        print("🔐 Testing AuthKit...")
        
        // Configure for Ruby server
        let config = AuthConfig(
            baseURL: URL(string: "https://auth.reidchatham.com/api")!,
            endpoints: .rubyServer
        )
        let authClient = AuthClient(config: config)
        
        do {
            // Test with a unique username
            let timestamp = Int(Date().timeIntervalSince1970)
            let username = "test_user_\(timestamp)"
            
            // Register new user
            let registration = AuthRegistration(
                username: username,
                email: "\(username)@example.com",
                password: "TestPassword123!"
            )
            
            print("📝 Registering user: \(username)")
            let token = try await authClient.register(registration: registration)
            print("✅ Registration successful! Token: \(token.accessToken.prefix(20))...")
            
            // Get profile
            print("👤 Fetching profile...")
            let profile = try await authClient.getProfile(token: token)
            print("✅ Profile: \(profile.username) - \(profile.email)")
            
            // Validate token
            print("🔍 Validating token...")
            let isValid = try await authClient.validateToken(token)
            print("✅ Token valid: \(isValid)")
            
            // Logout
            print("🚪 Logging out...")
            try await authClient.logout(token: token)
            print("✅ Logout successful!")
            
        } catch {
            print("❌ Error: \(error)")
        }
    }
}
```

Run with:
```bash
# Add AuthKit dependency to Package.swift, then:
swift run test_auth
```

## Example 3: iOS SwiftUI App

Here's how to build a complete iOS authentication flow:

### App Setup
```swift
// App.swift
import SwiftUI
import AuthKit

@main
struct MyAuthApp: App {
    @StateObject private var authManager = AuthManager(
        client: AuthClient(config: AuthConfig(
            baseURL: URL(string: "https://auth.reidchatham.com/api")!,
            endpoints: .rubyServer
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

### Main Content View
```swift
// ContentView.swift
import SwiftUI
import AuthKit

struct ContentView: View {
    @EnvironmentObject var authManager: AuthManager
    
    var body: some View {
        NavigationView {
            Group {
                switch authManager.authState {
                case .unauthenticated:
                    LoginView()
                case .loading:
                    ProgressView("Authenticating...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .authenticated:
                    DashboardView()
                }
            }
        }
        .task {
            await authManager.loadSavedAuth()
        }
    }
}
```

### Login View
```swift
// LoginView.swift
import SwiftUI
import AuthKit

struct LoginView: View {
    @EnvironmentObject var authManager: AuthManager
    @State private var username = ""
    @State private var password = ""
    @State private var email = ""
    @State private var isRegistering = false
    @State private var isLoading = false
    @State private var errorMessage: String?
    
    var body: some View {
        VStack(spacing: 20) {
            // Header
            VStack {
                Image(systemName: "person.circle.fill")
                    .font(.system(size: 80))
                    .foregroundColor(.blue)
                
                Text(isRegistering ? "Create Account" : "Welcome Back")
                    .font(.largeTitle)
                    .fontWeight(.bold)
            }
            .padding(.bottom, 30)
            
            // Form
            VStack(spacing: 15) {
                TextField("Username", text: $username)
                    .textFieldStyle(.roundedBorder)
                    .autocapitalization(.none)
                
                if isRegistering {
                    TextField("Email", text: $email)
                        .textFieldStyle(.roundedBorder)
                        .autocapitalization(.none)
                        .keyboardType(.emailAddress)
                }
                
                SecureField("Password", text: $password)
                    .textFieldStyle(.roundedBorder)
            }
            
            // Error message
            if let errorMessage = errorMessage {
                Text(errorMessage)
                    .foregroundColor(.red)
                    .font(.caption)
                    .multilineTextAlignment(.center)
            }
            
            // Action button
            Button(action: authenticate) {
                HStack {
                    if isLoading {
                        ProgressView()
                            .scaleEffect(0.8)
                    }
                    Text(isRegistering ? "Create Account" : "Sign In")
                }
                .frame(maxWidth: .infinity)
                .foregroundColor(.white)
                .padding()
                .background(Color.blue)
                .cornerRadius(10)
            }
            .disabled(isLoading || username.isEmpty || password.isEmpty || (isRegistering && email.isEmpty))
            
            // Toggle button
            Button(isRegistering ? "Already have an account? Sign In" : "Don't have an account? Sign Up") {
                withAnimation {
                    isRegistering.toggle()
                    errorMessage = nil
                }
            }
            .font(.caption)
            .foregroundColor(.blue)
        }
        .padding()
        .navigationBarHidden(true)
    }
    
    private func authenticate() {
        isLoading = true
        errorMessage = nil
        
        Task {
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
                    isLoading = false
                }
            }
        }
    }
}
```

### Dashboard View
```swift
// DashboardView.swift
import SwiftUI
import AuthKit

struct DashboardView: View {
    @EnvironmentObject var authManager: AuthManager
    
    var body: some View {
        VStack(spacing: 30) {
            // Profile Section
            if let profile = authManager.userProfile {
                VStack(spacing: 15) {
                    Image(systemName: "person.crop.circle.fill")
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
            }
            
            // Token Info
            if let token = authManager.currentToken {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Token Information")
                        .font(.headline)
                    
                    HStack {
                        Text("Type:")
                            .fontWeight(.medium)
                        Text(token.tokenType)
                            .foregroundColor(.secondary)
                    }
                    
                    HStack {
                        Text("Token:")
                            .fontWeight(.medium)
                        Text("\(token.accessToken.prefix(20))...")
                            .foregroundColor(.secondary)
                            .font(.system(.caption, design: .monospaced))
                    }
                    
                    if let expiresIn = token.expiresIn {
                        HStack {
                            Text("Expires in:")
                                .fontWeight(.medium)
                            Text("\(Int(expiresIn)) seconds")
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .padding()
                .background(Color.gray.opacity(0.1))
                .cornerRadius(10)
            }
            
            Spacer()
            
            // Logout Button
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
        .navigationTitle("Dashboard")
        .navigationBarTitleDisplayMode(.inline)
    }
}
```

## Example 4: Backend Integration (Server-Side Swift)

Here's how to use AuthKit in a Vapor backend:

```swift
// Package.swift dependencies
.package(url: "https://github.com/vapor/vapor.git", from: "4.0.0"),
.package(path: "../AuthKit.swift"), // Local path to AuthKit

// configure.swift
import Vapor
import AuthKit

public func configure(_ app: Application) throws {
    // Configure AuthKit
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

extension Request {
    var authClient: AuthClient {
        application.authClient
    }
}

// routes.swift
import Vapor
import AuthKit

func routes(_ app: Application) throws {
    // Public routes
    app.post("auth", "login") { req -> AuthToken in
        struct LoginRequest: Content {
            let username: String
            let password: String
        }
        
        let loginData = try req.content.decode(LoginRequest.self)
        let credentials = AuthCredentials(
            username: loginData.username,
            password: loginData.password
        )
        
        return try await req.authClient.login(credentials: credentials)
    }
    
    // Protected routes
    let protected = app.grouped(AuthMiddleware())
    
    protected.get("profile") { req -> UserProfile in
        let token = try req.requireToken()
        return try await req.authClient.getProfile(token: token)
    }
    
    protected.get("users") { req -> [UserProfile] in
        let token = try req.requireToken()
        return try await req.authClient.listUsers(token: token)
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
        
        let isValid = try await request.authClient.validateToken(token)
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

## Example 5: React Native Integration

If you want to use the Ruby auth server from React Native:

```javascript
// AuthService.js
class AuthService {
  constructor() {
    this.baseURL = 'https://auth.reidchatham.com/api';
    this.token = null;
  }

  async login(username, password) {
    const response = await fetch(`${this.baseURL}/login`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ username, password }),
    });

    if (response.ok) {
      const data = await response.json();
      this.token = data.token;
      return data;
    } else {
      throw new Error('Login failed');
    }
  }

  async getProfile() {
    if (!this.token) throw new Error('Not authenticated');

    const response = await fetch(`${this.baseURL}/profile`, {
      headers: {
        'Authorization': `Bearer ${this.token}`,
      },
    });

    if (response.ok) {
      return await response.json();
    } else {
      throw new Error('Failed to get profile');
    }
  }

  async validateToken() {
    if (!this.token) return false;

    try {
      const response = await fetch(`${this.baseURL}/verify`, {
        headers: {
          'Authorization': `Bearer ${this.token}`,
        },
      });

      if (response.ok) {
        const data = await response.json();
        return data.valid === true;
      }
      return false;
    } catch {
      return false;
    }
  }
}

export default new AuthService();
```

## Example 6: Testing Your Integration

```swift
// AuthKitIntegrationTest.swift
import XCTest
@testable import AuthKit

class MyAppAuthTests: XCTestCase {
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
        // Create unique test user
        let timestamp = Int(Date().timeIntervalSince1970)
        let username = "test_\(timestamp)"
        
        // 1. Register
        let registration = AuthRegistration(
            username: username,
            email: "\(username)@test.com",
            password: "TestPass123!"
        )
        
        let token = try await authClient.register(registration: registration)
        XCTAssertFalse(token.accessToken.isEmpty)
        
        // 2. Get Profile
        let profile = try await authClient.getProfile(token: token)
        XCTAssertEqual(profile.username, username)
        
        // 3. Validate Token
        let isValid = try await authClient.validateToken(token)
        XCTAssertTrue(isValid)
        
        // 4. Logout
        try await authClient.logout(token: token)
        
        print("✅ Complete auth flow test passed!")
    }
}
```

## Quick Start Recommendations

1. **Start with CLI** - Use the CLI tool to understand the API
2. **Try the SwiftUI example** - See complete integration patterns
3. **Read the server test report** - Understand compatibility
4. **Build incrementally** - Start simple, add features gradually

Each example builds on the previous one, showing you how to integrate AuthKit at different levels of complexity.