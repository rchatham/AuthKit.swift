# AuthKit Examples

This document provides comprehensive examples and code snippets for using AuthKit.swift in various scenarios and platforms.

## Table of Contents

- [Basic Usage](#basic-usage)
- [SwiftUI Integration](#swiftui-integration)
- [UIKit Integration](#uikit-integration)
- [Server-Side Swift](#server-side-swift)
- [Advanced Patterns](#advanced-patterns)
- [JWT Parsing](#jwt-parsing)
- [Convenience Request Methods](#convenience-request-methods)
- [Response Mapping](#response-mapping)
- [Testing Examples](#testing-examples)
- [Error Handling](#error-handling)
- [Complete Applications](#complete-applications)

## Basic Usage

### Simple Authentication Client

```swift
import AuthKit

// Initialize client for Ruby server
let config = AuthConfig(
    baseURL: URL(string: "https://auth.reidchatham.com/api")!,
    endpoints: .rubyServer
)
let authClient = AuthClient(config: config)

// Register a new user
let registration = AuthRegistration(
    username: "newuser",
    email: "user@example.com",
    password: "SecurePassword123!"
)

do {
    let token = try await authClient.register(registration: registration)
    print("Registration successful: \(token.accessToken)")
} catch {
    print("Registration failed: \(error)")
}

// Login
let credentials = AuthCredentials(
    username: "user@example.com",
    password: "SecurePassword123!"
)

do {
    let token = try await authClient.login(credentials: credentials)
    print("Login successful!")
    
    // Get user profile
    let profile = try await authClient.getProfile(token: token)
    print("Welcome, \(profile.username)!")
    
} catch {
    print("Login failed: \(error)")
}
```

### Token Management

```swift
import AuthKit

class TokenManager {
    private let authClient: AuthClient
    private var currentToken: AuthToken?
    
    init(authClient: AuthClient) {
        self.authClient = authClient
    }
    
    func validateAndRefreshIfNeeded() async throws -> AuthToken {
        guard let token = currentToken else {
            throw AuthError.noToken
        }
        
        // Check if token is still valid
        let isValid = try await authClient.validateToken(token)
        
        if isValid {
            return token
        } else {
            // Try to refresh
            let newToken = try await authClient.refreshToken(token)
            currentToken = newToken
            return newToken
        }
    }
    
    func performAuthenticatedRequest() async throws {
        let validToken = try await validateAndRefreshIfNeeded()
        
        // Use the token for authenticated requests
        let profile = try await authClient.getProfile(token: validToken)
        print("Current user: \(profile.username)")
    }
}
```

## SwiftUI Integration

### Complete App with Authentication

```swift
import SwiftUI
import AuthKit

@main
struct MyApp: App {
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
                DashboardView()
            }
        }
        .task {
            await authManager.loadSavedAuth()
        }
    }
}
```

### Custom Login View

```swift
import SwiftUI
import AuthKit

struct CustomLoginView: View {
    @EnvironmentObject var authManager: AuthManager
    @State private var username = ""
    @State private var password = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    
    var body: some View {
        VStack(spacing: 20) {
            Image("app_logo")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(height: 100)
            
            Text("Welcome Back")
                .font(.largeTitle)
                .fontWeight(.bold)
            
            VStack(spacing: 15) {
                TextField("Username or Email", text: $username)
                    .textFieldStyle(.roundedBorder)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                
                SecureField("Password", text: $password)
                    .textFieldStyle(.roundedBorder)
            }
            
            if let errorMessage = errorMessage {
                Text(errorMessage)
                    .foregroundColor(.red)
                    .font(.caption)
            }
            
            Button(action: login) {
                HStack {
                    if isLoading {
                        ProgressView()
                            .scaleEffect(0.8)
                    }
                    Text("Sign In")
                }
                .frame(maxWidth: .infinity)
                .foregroundColor(.white)
                .padding()
                .background(Color.blue)
                .cornerRadius(10)
            }
            .disabled(isLoading || username.isEmpty || password.isEmpty)
            
            NavigationLink("Don't have an account? Sign up", destination: RegisterView())
                .font(.caption)
        }
        .padding()
        .navigationBarHidden(true)
    }
    
    private func login() {
        isLoading = true
        errorMessage = nil
        
        Task {
            do {
                let credentials = AuthCredentials(username: username, password: password)
                try await authManager.login(credentials: credentials)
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

### Protected View with AuthRequired

```swift
import SwiftUI
import AuthKitUI

struct ProfileView: View {
    @EnvironmentObject var authManager: AuthManager
    
    var body: some View {
        AuthRequired {
            VStack(spacing: 20) {
                if let profile = authManager.userProfile {
                    AsyncImage(url: URL(string: "https://api.dicebear.com/7.x/initials/svg?seed=\(profile.username)")) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    } placeholder: {
                        ProgressView()
                    }
                    .frame(width: 100, height: 100)
                    .clipShape(Circle())
                    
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
                    }
                    
                    if let createdAt = profile.createdAt {
                        Text("Member since \(formatDate(createdAt))")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                } else {
                    ProgressView("Loading profile...")
                }
                
                Button("Sign Out") {
                    Task {
                        await authManager.logout()
                    }
                }
                .foregroundColor(.red)
            }
            .padding()
            .navigationTitle("Profile")
        }
    }
    
    private func formatDate(_ dateString: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSZ"
        
        if let date = formatter.date(from: dateString) {
            let displayFormatter = DateFormatter()
            displayFormatter.dateStyle = .long
            return displayFormatter.string(from: date)
        }
        
        return dateString
    }
}
```

### Admin Dashboard

```swift
import SwiftUI
import AuthKit

struct AdminDashboardView: View {
    @EnvironmentObject var authManager: AuthManager
    @State private var users: [UserProfile] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    
    var body: some View {
        NavigationView {
            VStack {
                if isLoading {
                    ProgressView("Loading users...")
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
            .navigationTitle("Users")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Refresh") {
                        loadUsers()
                    }
                }
            }
        }
        .task {
            loadUsers()
        }
    }
    
    private func loadUsers() {
        guard let token = authManager.currentToken else { return }
        
        isLoading = true
        errorMessage = nil
        
        Task {
            do {
                let client = authManager.client
                let loadedUsers = try await client.listUsers(token: token)
                
                await MainActor.run {
                    self.users = loadedUsers
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                    self.isLoading = false
                }
            }
        }
    }
}

struct UserRowView: View {
    let user: UserProfile
    
    var body: some View {
        HStack {
            VStack(alignment: .leading) {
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
            }
            
            Spacer()
            
            Text("ID: \(user.id)")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 2)
    }
}
```

## UIKit Integration

### Authentication View Controller

```swift
import UIKit
import AuthKit

class AuthViewController: UIViewController {
    @IBOutlet weak var usernameTextField: UITextField!
    @IBOutlet weak var passwordTextField: UITextField!
    @IBOutlet weak var loginButton: UIButton!
    @IBOutlet weak var activityIndicator: UIActivityIndicatorView!
    
    private let authClient: AuthClient
    
    init(authClient: AuthClient) {
        self.authClient = authClient
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
    }
    
    private func setupUI() {
        title = "Sign In"
        
        loginButton.addTarget(self, action: #selector(loginTapped), for: .touchUpInside)
        
        // Configure text fields
        usernameTextField.autocapitalizationType = .none
        usernameTextField.keyboardType = .emailAddress
        passwordTextField.isSecureTextEntry = true
        
        // Add text field delegates for validation
        usernameTextField.addTarget(self, action: #selector(textFieldChanged), for: .editingChanged)
        passwordTextField.addTarget(self, action: #selector(textFieldChanged), for: .editingChanged)
    }
    
    @objc private func textFieldChanged() {
        loginButton.isEnabled = !(usernameTextField.text?.isEmpty ?? true) && 
                                !(passwordTextField.text?.isEmpty ?? true)
    }
    
    @objc private func loginTapped() {
        guard let username = usernameTextField.text?.trimmingCharacters(in: .whitespaces),
              let password = passwordTextField.text?.trimmingCharacters(in: .whitespaces),
              !username.isEmpty, !password.isEmpty else {
            showAlert(title: "Error", message: "Please enter username and password")
            return
        }
        
        performLogin(username: username, password: password)
    }
    
    private func performLogin(username: String, password: String) {
        setLoading(true)
        
        let credentials = AuthCredentials(username: username, password: password)
        
        Task {
            do {
                let token = try await authClient.login(credentials: credentials)
                
                await MainActor.run {
                    self.setLoading(false)
                    self.loginSuccessful(token: token)
                }
            } catch {
                await MainActor.run {
                    self.setLoading(false)
                    self.showAlert(title: "Login Failed", message: error.localizedDescription)
                }
            }
        }
    }
    
    private func setLoading(_ loading: Bool) {
        loginButton.isEnabled = !loading
        usernameTextField.isEnabled = !loading
        passwordTextField.isEnabled = !loading
        
        if loading {
            activityIndicator.startAnimating()
            loginButton.setTitle("", for: .normal)
        } else {
            activityIndicator.stopAnimating()
            loginButton.setTitle("Sign In", for: .normal)
        }
    }
    
    private func loginSuccessful(token: AuthToken) {
        // Navigate to main app or notify delegate
        NotificationCenter.default.post(name: .userDidLogin, object: token)
        
        // Or use delegate pattern
        // delegate?.authViewController(self, didLoginWith: token)
    }
    
    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}

extension Notification.Name {
    static let userDidLogin = Notification.Name("userDidLogin")
    static let userDidLogout = Notification.Name("userDidLogout")
}
```

### Auth Manager for UIKit

```swift
import Foundation
import AuthKit

class UIKitAuthManager: ObservableObject {
    @Published var isAuthenticated = false
    @Published var currentUser: UserProfile?
    @Published var isLoading = false
    
    private let authClient: AuthClient
    private let tokenStorage: TokenStorage
    private var currentToken: AuthToken?
    
    init(authClient: AuthClient, tokenStorage: TokenStorage = KeychainTokenStorage()) {
        self.authClient = authClient
        self.tokenStorage = tokenStorage
        
        // Load saved token on initialization
        Task {
            await loadSavedToken()
        }
    }
    
    func login(username: String, password: String) async throws {
        await setLoading(true)
        
        let credentials = AuthCredentials(username: username, password: password)
        
        do {
            let token = try await authClient.login(credentials: credentials)
            
            // Save token
            try await tokenStorage.saveToken(token)
            
            // Load user profile
            let profile = try await authClient.getProfile(token: token)
            
            await MainActor.run {
                self.currentToken = token
                self.currentUser = profile
                self.isAuthenticated = true
                self.isLoading = false
            }
            
            NotificationCenter.default.post(name: .userDidLogin, object: token)
            
        } catch {
            await setLoading(false)
            throw error
        }
    }
    
    func logout() async {
        await setLoading(true)
        
        do {
            if let token = currentToken {
                try await authClient.logout(token: token)
            }
        } catch {
            // Continue with logout even if server call fails
            print("Logout error: \(error)")
        }
        
        // Clear local state
        try? await tokenStorage.clearToken()
        
        await MainActor.run {
            self.currentToken = nil
            self.currentUser = nil
            self.isAuthenticated = false
            self.isLoading = false
        }
        
        NotificationCenter.default.post(name: .userDidLogout, object: nil)
    }
    
    private func loadSavedToken() async {
        do {
            if let savedToken = try await tokenStorage.loadToken() {
                // Validate the saved token
                let isValid = try await authClient.validateToken(savedToken)
                
                if isValid {
                    let profile = try await authClient.getProfile(token: savedToken)
                    
                    await MainActor.run {
                        self.currentToken = savedToken
                        self.currentUser = profile
                        self.isAuthenticated = true
                    }
                } else {
                    // Token invalid, clear it
                    try await tokenStorage.clearToken()
                }
            }
        } catch {
            print("Failed to load saved token: \(error)")
            try? await tokenStorage.clearToken()
        }
    }
    
    @MainActor
    private func setLoading(_ loading: Bool) {
        isLoading = loading
    }
}
```

## Server-Side Swift

### Vapor Integration

```swift
import Vapor
import AuthKit

// Configure AuthKit for Vapor
func configure(_ app: Application) throws {
    // Configure AuthKit
    app.authClient = AuthClient(config: AuthConfig(
        baseURL: URL(string: "https://auth.reidchatham.com/api")!,
        endpoints: .rubyServer
    ))
    
    // Register routes
    try routes(app)
}

// Authentication middleware
struct AuthMiddleware: AsyncMiddleware {
    func respond(to request: Request, chainingTo next: AsyncResponder) async throws -> Response {
        guard let authorization = request.headers["Authorization"].first,
              authorization.hasPrefix("Bearer ") else {
            throw Abort(.unauthorized, reason: "Missing authorization header")
        }
        
        let tokenString = String(authorization.dropFirst(7))
        let token = AuthToken(accessToken: tokenString)
        
        // Validate token with auth server
        let authClient = request.application.authClient
        let isValid = try await authClient.validateToken(token)
        
        guard isValid else {
            throw Abort(.unauthorized, reason: "Invalid token")
        }
        
        // Store token in request for use in handlers
        request.auth.token = token
        
        return try await next.respond(to: request)
    }
}

// Custom request extension
extension Request {
    var authClient: AuthClient {
        return application.authClient
    }
}

extension Application {
    private struct AuthClientKey: StorageKey {
        typealias Value = AuthClient
    }
    
    var authClient: AuthClient {
        get {
            storage[AuthClientKey.self]!
        }
        set {
            storage[AuthClientKey.self] = newValue
        }
    }
}

extension Request {
    private struct AuthTokenKey: StorageKey {
        typealias Value = AuthToken
    }
    
    var token: AuthToken? {
        get { storage[AuthTokenKey.self] }
        set { storage[AuthTokenKey.self] = newValue }
    }
}

// Route handlers
func routes(_ app: Application) throws {
    // Public routes
    app.post("register") { req -> Response in
        struct RegisterRequest: Content {
            let username: String
            let email: String
            let password: String
        }
        
        let registerData = try req.content.decode(RegisterRequest.self)
        let registration = AuthRegistration(
            username: registerData.username,
            email: registerData.email,
            password: registerData.password
        )
        
        let token = try await req.authClient.register(registration: registration)
        return try await token.encodeResponse(for: req)
    }
    
    app.post("login") { req -> Response in
        struct LoginRequest: Content {
            let username: String
            let password: String
        }
        
        let loginData = try req.content.decode(LoginRequest.self)
        let credentials = AuthCredentials(
            username: loginData.username,
            password: loginData.password
        )
        
        let token = try await req.authClient.login(credentials: credentials)
        return try await token.encodeResponse(for: req)
    }
    
    // Protected routes
    let protected = app.grouped(AuthMiddleware())
    
    protected.get("profile") { req -> UserProfile in
        guard let token = req.token else {
            throw Abort(.unauthorized)
        }
        
        return try await req.authClient.getProfile(token: token)
    }
    
    protected.post("logout") { req -> HTTPStatus in
        guard let token = req.token else {
            throw Abort(.unauthorized)
        }
        
        try await req.authClient.logout(token: token)
        return .noContent
    }
}
```

### Perfect Integration

```swift
import PerfectHTTP
import PerfectHTTPServer
import AuthKit

// Perfect server setup
func setupPerfectServer() {
    let authClient = AuthClient(config: AuthConfig(
        baseURL: URL(string: "https://auth.reidchatham.com/api")!,
        endpoints: .rubyServer
    ))
    
    var routes = Routes()
    
    // Authentication routes
    routes.add(method: .post, uri: "/login") { request, response in
        do {
            guard let postBody = request.postBodyString,
                  let data = postBody.data(using: .utf8),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let username = json["username"] as? String,
                  let password = json["password"] as? String else {
                response.status = .badRequest
                response.appendBody(string: "Invalid request")
                response.completed()
                return
            }
            
            let credentials = AuthCredentials(username: username, password: password)
            
            Task {
                do {
                    let token = try await authClient.login(credentials: credentials)
                    
                    let tokenData = try JSONEncoder().encode(token)
                    response.setHeader(.contentType, value: "application/json")
                    response.appendBody(data: tokenData)
                    response.completed()
                } catch {
                    response.status = .unauthorized
                    response.appendBody(string: error.localizedDescription)
                    response.completed()
                }
            }
        } catch {
            response.status = .internalServerError
            response.appendBody(string: "Server error")
            response.completed()
        }
    }
    
    routes.add(method: .get, uri: "/profile") { request, response in
        guard let authHeader = request.header(.authorization),
              authHeader.hasPrefix("Bearer "),
              let tokenString = authHeader.components(separatedBy: " ").last else {
            response.status = .unauthorized
            response.appendBody(string: "Missing authorization")
            response.completed()
            return
        }
        
        let token = AuthToken(accessToken: tokenString)
        
        Task {
            do {
                let profile = try await authClient.getProfile(token: token)
                
                let profileData = try JSONEncoder().encode(profile)
                response.setHeader(.contentType, value: "application/json")
                response.appendBody(data: profileData)
                response.completed()
            } catch {
                response.status = .unauthorized
                response.appendBody(string: error.localizedDescription)
                response.completed()
            }
        }
    }
    
    try HTTPServer.launch(name: "AuthKit Perfect Server",
                         port: 8080,
                         routes: routes)
}
```

## Advanced Patterns

### Custom Network Client with Retry Logic

```swift
import Foundation
import AuthKit

class RetryNetworkClient: NetworkClient {
    private let baseClient: NetworkClient
    private let maxRetries: Int
    private let retryDelay: TimeInterval
    
    init(baseClient: NetworkClient = URLSessionNetworkClient(), 
         maxRetries: Int = 3, 
         retryDelay: TimeInterval = 1.0) {
        self.baseClient = baseClient
        self.maxRetries = maxRetries
        self.retryDelay = retryDelay
    }
    
    func request<T: Codable>(
        url: URL,
        method: HTTPMethod,
        headers: [String: String]?,
        body: Data?
    ) async throws -> T {
        var lastError: Error?
        
        for attempt in 0...maxRetries {
            do {
                return try await baseClient.request(
                    url: url,
                    method: method,
                    headers: headers,
                    body: body
                )
            } catch {
                lastError = error
                
                // Don't retry on client errors (4xx)
                if let authError = error as? AuthError,
                   case .serverError(let code, _) = authError,
                   code >= 400 && code < 500 {
                    throw error
                }
                
                // Don't retry on the last attempt
                if attempt < maxRetries {
                    try await Task.sleep(nanoseconds: UInt64(retryDelay * 1_000_000_000))
                }
            }
        }
        
        throw lastError ?? AuthError.unknown(NSError(domain: "RetryNetworkClient", code: -1))
    }
}

// Usage
let retryClient = RetryNetworkClient(maxRetries: 3, retryDelay: 2.0)
let authClient = AuthClient(config: config, networkClient: retryClient)
```

### Custom Token Storage with Encryption

```swift
import Foundation
import CryptoKit
import AuthKit

class EncryptedTokenStorage: TokenStorage {
    private let key = SymmetricKey(size: .bits256)
    private let userDefaults = UserDefaults.standard
    private let tokenKey = "encrypted_auth_token"
    
    func saveToken(_ token: AuthToken) async throws {
        let tokenData = try JSONEncoder().encode(token)
        let sealedBox = try AES.GCM.seal(tokenData, using: key)
        
        let encryptedData = sealedBox.combined
        userDefaults.set(encryptedData, forKey: tokenKey)
    }
    
    func loadToken() async throws -> AuthToken? {
        guard let encryptedData = userDefaults.data(forKey: tokenKey) else {
            return nil
        }
        
        let sealedBox = try AES.GCM.SealedBox(combined: encryptedData)
        let decryptedData = try AES.GCM.open(sealedBox, using: key)
        
        return try JSONDecoder().decode(AuthToken.self, from: decryptedData)
    }
    
    func clearToken() async throws {
        userDefaults.removeObject(forKey: tokenKey)
    }
}
```

### Auth State Machine

```swift
import Foundation
import AuthKit

enum AuthenticationState {
    case initial
    case authenticating
    case authenticated(AuthToken, UserProfile)
    case refreshing(AuthToken)
    case error(Error)
    case unauthenticated
}

@MainActor
class AuthStateMachine: ObservableObject {
    @Published private(set) var state: AuthenticationState = .initial
    
    private let authClient: AuthClient
    private let tokenStorage: TokenStorage
    
    init(authClient: AuthClient, tokenStorage: TokenStorage = KeychainTokenStorage()) {
        self.authClient = authClient
        self.tokenStorage = tokenStorage
    }
    
    func initialize() async {
        guard case .initial = state else { return }
        
        do {
            if let savedToken = try await tokenStorage.loadToken() {
                await validateSavedToken(savedToken)
            } else {
                state = .unauthenticated
            }
        } catch {
            state = .error(error)
        }
    }
    
    func login(credentials: AuthCredentials) async {
        guard case .unauthenticated = state else { return }
        
        state = .authenticating
        
        do {
            let token = try await authClient.login(credentials: credentials)
            let profile = try await authClient.getProfile(token: token)
            
            try await tokenStorage.saveToken(token)
            state = .authenticated(token, profile)
        } catch {
            state = .error(error)
        }
    }
    
    func logout() async {
        switch state {
        case .authenticated(let token, _):
            try? await authClient.logout(token: token)
            fallthrough
        default:
            try? await tokenStorage.clearToken()
            state = .unauthenticated
        }
    }
    
    func refreshTokenIfNeeded() async {
        guard case .authenticated(let token, let profile) = state else { return }
        
        // Check if token needs refresh (implement your logic here)
        let needsRefresh = shouldRefreshToken(token)
        
        if needsRefresh {
            state = .refreshing(token)
            
            do {
                let newToken = try await authClient.refreshToken(token)
                try await tokenStorage.saveToken(newToken)
                state = .authenticated(newToken, profile)
            } catch {
                state = .error(error)
            }
        }
    }
    
    private func validateSavedToken(_ token: AuthToken) async {
        do {
            let isValid = try await authClient.validateToken(token)
            
            if isValid {
                let profile = try await authClient.getProfile(token: token)
                state = .authenticated(token, profile)
            } else {
                try await tokenStorage.clearToken()
                state = .unauthenticated
            }
        } catch {
            state = .error(error)
        }
    }
    
    private func shouldRefreshToken(_ token: AuthToken) -> Bool {
        // Implement token expiry checking logic
        // This is a simplified example
        guard let expiresIn = token.expiresIn else { return false }

        // Refresh if token expires in less than 5 minutes
        return expiresIn < 300
    }
}
```

## JWT Parsing

AuthKit includes zero-dependency JWT parsing utilities for extracting claims from JWT tokens without external libraries.

### Basic JWT Parsing

```swift
import AuthKit

// Parse a JWT token string
let jwtToken = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxMjM0NTY3ODkwIiwibmFtZSI6IkpvaG4gRG9lIiwiZXhwIjoxNzM1Njg5NjAwfQ.signature"

do {
    let components = try JWTParser.parse(jwtToken)

    // Access header information
    print("Algorithm: \(components.header["alg"] ?? "unknown")")
    print("Token type: \(components.header["typ"] ?? "unknown")")

    // Access standard claims
    if let subject = components.subject {
        print("Subject: \(subject)")
    }
    if let issuer = components.issuer {
        print("Issuer: \(issuer)")
    }
    if let expirationDate = components.expirationDate {
        print("Expires: \(expirationDate)")
    }

    // Check if token is expired
    print("Is expired: \(components.isExpired)")
    print("Is expired (with 60s buffer): \(components.isExpired(buffer: 60))")

} catch JWTParseError.invalidFormat {
    print("Token doesn't have three parts")
} catch JWTParseError.invalidBase64 {
    print("Base64 decoding failed")
} catch JWTParseError.invalidJSON {
    print("JSON parsing failed")
}
```

### JWT Parsing with AuthToken Extension

```swift
import AuthKit

// Get a token from authentication
let token = try await authClient.login(credentials: credentials)

// Check if the token is a JWT
if token.isJWT {
    // Parse and access JWT claims directly from the token
    do {
        let jwtComponents = try token.parseJWT()

        // Access claims using type-safe methods
        if let userId: Int = token.getJWTClaim("user_id", as: Int.self) {
            print("User ID: \(userId)")
        }

        if let roles: [String] = token.getJWTClaim("roles", as: [String].self) {
            print("Roles: \(roles.joined(separator: ", "))")
        }

        // Use convenience properties
        print("Subject: \(token.jwtSubject ?? "unknown")")
        print("Issuer: \(token.jwtIssuer ?? "unknown")")

        // Check expiration with buffer
        if token.isJWTExpired(buffer: 300) {
            print("Token will expire within 5 minutes, consider refreshing")
        }

    } catch {
        print("Failed to parse JWT: \(error)")
    }
}
```

### Extract Custom Claims

```swift
import AuthKit

// Parse custom claims from your JWT payload
let token = AuthToken(accessToken: jwtString)

do {
    let claims = try token.parseJWTClaims()

    // Access any custom claim
    if let orgId = claims["organization_id"] as? String {
        print("Organization: \(orgId)")
    }

    if let permissions = claims["permissions"] as? [String] {
        print("Permissions: \(permissions)")
    }

    // Access nested claims
    if let metadata = claims["metadata"] as? [String: Any],
       let tier = metadata["subscription_tier"] as? String {
        print("Subscription tier: \(tier)")
    }

} catch {
    print("Failed to parse claims: \(error)")
}
```

### Proactive Token Refresh Based on JWT Expiry

```swift
import AuthKit

class SmartTokenManager {
    private let authManager: AuthManager
    private let refreshBuffer: TimeInterval = 300 // 5 minutes

    init(authManager: AuthManager) {
        self.authManager = authManager
    }

    /// Check if the current token needs refreshing based on JWT expiry
    func checkAndRefreshIfNeeded() async throws {
        guard let token = authManager.currentToken else {
            throw AuthError.noToken
        }

        // Use JWT parsing to check actual expiration
        if token.isJWT {
            if token.isJWTExpired(buffer: refreshBuffer) {
                print("Token expires soon, refreshing...")
                try await authManager.refreshToken()
            } else if let expDate = token.jwtExpirationDate {
                let timeUntilExpiry = expDate.timeIntervalSinceNow
                print("Token valid for \(Int(timeUntilExpiry / 60)) more minutes")
            }
        } else {
            // Fall back to server-side validation for non-JWT tokens
            try await authManager.validateToken()
        }
    }

    /// Get the user ID from the JWT without a server call
    func getUserIdFromToken() -> String? {
        return authManager.currentToken?.jwtSubject
    }
}
```

## Convenience Request Methods

AuthKit provides simple one-liner methods for making authenticated API calls.

### Basic HTTP Methods

```swift
import AuthKit

// Initialize AuthManager
let authManager = AuthManager(
    client: AuthClient(config: AuthConfig(
        baseURL: URL(string: "https://api.example.com")!,
        endpoints: .rubyServer
    ))
)

// Login first
try await authManager.login(credentials: credentials)

// GET request - fetch user data
struct User: Codable {
    let id: Int
    let name: String
    let email: String
}

let user: User = try await authManager.get("/users/me")
print("User: \(user.name)")

// GET with custom headers
let userWithHeaders: User = try await authManager.get(
    "/users/me",
    headers: ["X-Custom-Header": "value"]
)

// POST request - create a new item
struct CreateItemRequest: Codable {
    let name: String
    let description: String
}

struct Item: Codable {
    let id: Int
    let name: String
    let description: String
    let createdAt: String
}

let newItem = CreateItemRequest(name: "Widget", description: "A useful widget")
let createdItem: Item = try await authManager.post("/items", body: newItem)
print("Created item with ID: \(createdItem.id)")

// PUT request - full update
struct UpdateItemRequest: Codable {
    let name: String
    let description: String
}

let updateData = UpdateItemRequest(name: "Updated Widget", description: "An even better widget")
let updatedItem: Item = try await authManager.put("/items/\(createdItem.id)", body: updateData)

// PATCH request - partial update
struct PatchItemRequest: Codable {
    let name: String?
    let description: String?
}

let patchData = PatchItemRequest(name: "Renamed Widget", description: nil)
let patchedItem: Item = try await authManager.patch("/items/\(createdItem.id)", body: patchData)

// DELETE request
struct DeleteResponse: Codable {
    let success: Bool
    let message: String?
}

let deleteResult: DeleteResponse = try await authManager.delete("/items/\(createdItem.id)")
print("Deleted: \(deleteResult.success)")
```

### Using AuthenticatedRequestBuilder for Complex Requests

```swift
import AuthKit

// Build complex requests with fluent API
let builder = authManager.authenticatedRequest("/api/search")
    .method(.post)
    .header("X-Request-ID", UUID().uuidString)
    .header("Accept-Language", "en-US")

// Execute with typed response
struct SearchResponse: Codable {
    let results: [SearchResult]
    let totalCount: Int
}

struct SearchResult: Codable {
    let id: Int
    let title: String
    let score: Double
}

struct SearchRequest: Codable {
    let query: String
    let filters: [String: String]
    let limit: Int
}

let searchRequest = SearchRequest(
    query: "swift authentication",
    filters: ["category": "libraries"],
    limit: 20
)

let response: SearchResponse = try await builder
    .body(searchRequest)
    .execute()

print("Found \(response.totalCount) results")
for result in response.results {
    print("- \(result.title) (score: \(result.score))")
}
```

### File Upload with Progress

```swift
import AuthKit

// Upload data with custom content type
struct UploadResponse: Codable {
    let fileId: String
    let url: String
}

let imageData = try Data(contentsOf: imageURL)

let uploadResponse: UploadResponse = try await authManager.authenticatedRequest("/upload")
    .method(.post)
    .header("Content-Type", "image/jpeg")
    .body(imageData)
    .execute()

print("Uploaded file: \(uploadResponse.url)")
```

### Handling API Responses

```swift
import AuthKit

// Handle API errors gracefully
do {
    let items: [Item] = try await authManager.get("/items")
    print("Loaded \(items.count) items")

} catch AuthError.forbidden(let message) {
    print("Access denied: \(message ?? "No permission")")

} catch AuthError.notFound(let message) {
    print("Resource not found: \(message ?? "Not found")")

} catch AuthError.rateLimited(let retryAfter) {
    print("Rate limited, retry after \(retryAfter) seconds")

} catch AuthError.serverError(let code, let message) {
    print("Server error \(code): \(message ?? "Unknown")")

} catch AuthError.noToken {
    print("Not authenticated, redirecting to login...")

} catch {
    print("Unexpected error: \(error)")
}
```

## Response Mapping

Configure AuthKit to work with any API response structure using flexible response mapping.

### Default Response Mapping

```swift
import AuthKit

// By default, AuthKit expects standard OAuth response format:
// {
//   "access_token": "...",
//   "token_type": "Bearer",
//   "expires_in": 3600,
//   "refresh_token": "..."
// }

let config = AuthConfig(
    baseURL: URL(string: "https://oauth.example.com")!,
    endpoints: .default  // Uses default response mapping
)

let authClient = AuthClient(config: config)
```

### Ruby Server Response Mapping

```swift
import AuthKit

// For Ruby servers that return:
// {
//   "token": "...",
//   "user_id": 123
// }

let config = AuthConfig(
    baseURL: URL(string: "https://auth.example.com/api")!,
    endpoints: .rubyServer  // Uses Ruby server response mapping
)

let authClient = AuthClient(config: config)
```

### Custom Response Mapping

```swift
import AuthKit

// Configure mapping for your custom API response format
// Example API returns:
// {
//   "data": {
//     "auth": {
//       "jwt": "...",
//       "refresh": "...",
//       "validity": 7200
//     }
//   }
// }

let customMapping = ResponseMappingConfiguration(
    accessTokenPath: "data.auth.jwt",
    refreshTokenPath: "data.auth.refresh",
    expiresInPath: "data.auth.validity",
    tokenTypePath: nil  // Will default to "Bearer"
)

let config = AuthConfig(
    baseURL: URL(string: "https://api.example.com")!,
    endpoints: .default,
    responseMapping: customMapping
)

let authClient = AuthClient(config: config)

// AuthKit will now correctly extract tokens from nested responses
let token = try await authClient.login(credentials: credentials)
print("Token: \(token.accessToken)")
```

### Response Mapping for Profile Data

```swift
import AuthKit

// Configure mapping for custom profile response format
// Example API returns:
// {
//   "user": {
//     "uid": 123,
//     "handle": "johndoe",
//     "mail": "john@example.com",
//     "admin_flag": true,
//     "registered_at": "2024-01-01T00:00:00Z"
//   }
// }

let profileMapping = ProfileMappingConfiguration(
    idPath: "user.uid",
    usernamePath: "user.handle",
    emailPath: "user.mail",
    isAdminPath: "user.admin_flag",
    createdAtPath: "user.registered_at"
)

let config = AuthConfig(
    baseURL: URL(string: "https://api.example.com")!,
    endpoints: .default,
    profileMapping: profileMapping
)

let authClient = AuthClient(config: config)

// Profile data is correctly mapped
let profile = try await authClient.getProfile(token: token)
print("User: \(profile.username)")  // "johndoe"
print("Admin: \(profile.isAdmin)")  // true
```

### Combining Multiple Mappings

```swift
import AuthKit

// Full custom configuration for a non-standard API
let tokenMapping = ResponseMappingConfiguration(
    accessTokenPath: "response.credentials.access",
    refreshTokenPath: "response.credentials.refresh",
    expiresInPath: "response.credentials.ttl",
    tokenTypePath: "response.credentials.type"
)

let profileMapping = ProfileMappingConfiguration(
    idPath: "response.account.id",
    usernamePath: "response.account.displayName",
    emailPath: "response.account.primaryEmail",
    isAdminPath: "response.account.roles.isAdministrator",
    createdAtPath: "response.account.metadata.createdAt"
)

let customEndpoints = AuthEndpoints(
    login: "/v2/auth/login",
    register: "/v2/auth/signup",
    logout: "/v2/auth/logout",
    validate: "/v2/auth/verify",
    refresh: "/v2/auth/refresh",
    profile: "/v2/users/current"
)

let config = AuthConfig(
    baseURL: URL(string: "https://api.example.com")!,
    endpoints: customEndpoints,
    responseMapping: tokenMapping,
    profileMapping: profileMapping
)

let authClient = AuthClient(config: config)
```

## Testing Examples

### Unit Testing with Mock Client

```swift
import XCTest
@testable import AuthKit

class AuthKitTests: XCTestCase {
    var mockNetworkClient: MockNetworkClient!
    var authClient: AuthClient!
    
    override func setUp() {
        super.setUp()
        mockNetworkClient = MockNetworkClient()
        
        let config = AuthConfig(
            baseURL: URL(string: "https://api.example.com")!,
            endpoints: .rubyServer
        )
        authClient = AuthClient(config: config, networkClient: mockNetworkClient)
    }
    
    func testSuccessfulLogin() async throws {
        // Setup mock response
        mockNetworkClient.rubyTokenResponse = RubyTokenResponseData(
            token: "test_token_123",
            userId: 456
        )
        
        let credentials = AuthCredentials(username: "test", password: "password")
        let token = try await authClient.login(credentials: credentials)
        
        XCTAssertEqual(token.accessToken, "test_token_123")
        XCTAssertEqual(token.tokenType, "Bearer")
    }
    
    func testFailedLogin() async {
        // Setup mock to throw error
        mockNetworkClient.shouldFailFirst = true
        mockNetworkClient.failureError = AuthError.unauthorized
        
        let credentials = AuthCredentials(username: "invalid", password: "wrong")
        
        do {
            _ = try await authClient.login(credentials: credentials)
            XCTFail("Expected login to fail")
        } catch AuthError.unauthorized {
            // Expected
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
    
    func testTokenValidation() async throws {
        mockNetworkClient.validationResponse = ValidationResponseData(
            valid: true,
            userId: 123
        )
        
        let token = AuthToken(accessToken: "valid_token")
        let isValid = try await authClient.validateToken(token)
        
        XCTAssertTrue(isValid)
    }
}

// Mock network client for testing
class MockNetworkClient: NetworkClient {
    var rubyTokenResponse: RubyTokenResponseData?
    var standardTokenResponse: TokenResponseData?
    var validationResponse: ValidationResponseData?
    var userProfileResponse: UserProfile?
    var shouldFailFirst = false
    var failureError: Error = AuthError.networkError(NSError(domain: "test", code: 0))
    
    func request<T: Codable>(
        url: URL,
        method: HTTPMethod,
        headers: [String: String]?,
        body: Data?
    ) async throws -> T {
        if shouldFailFirst {
            throw failureError
        }
        
        let responseTypeName = String(describing: T.self)
        
        if responseTypeName.contains("RubyTokenResponse"), let response = rubyTokenResponse {
            let data = try JSONEncoder().encode(response)
            return try JSONDecoder().decode(T.self, from: data)
        }
        
        if responseTypeName.contains("ValidationResponse"), let response = validationResponse {
            let data = try JSONEncoder().encode(response)
            return try JSONDecoder().decode(T.self, from: data)
        }
        
        // Add more mock responses as needed
        
        throw AuthError.invalidResponse
    }
}
```

### Integration Testing

```swift
import XCTest
@testable import AuthKit

class AuthKitIntegrationTests: XCTestCase {
    var authClient: AuthClient!
    
    override func setUp() {
        super.setUp()
        
        let config = AuthConfig(
            baseURL: URL(string: "https://auth.reidchatham.com/api")!,
            endpoints: .rubyServer
        )
        authClient = AuthClient(config: config)
    }
    
    func testLiveServerHealthCheck() async throws {
        // Test that we can reach the server
        let url = URL(string: "https://auth.reidchatham.com/api/health")!
        let (_, response) = try await URLSession.shared.data(from: url)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            XCTFail("Invalid response type")
            return
        }
        
        XCTAssertEqual(httpResponse.statusCode, 200)
    }
    
    func testInvalidCredentials() async {
        let credentials = AuthCredentials(
            username: "invalid_user_\(UUID().uuidString)",
            password: "wrong_password"
        )
        
        do {
            _ = try await authClient.login(credentials: credentials)
            XCTFail("Expected login to fail")
        } catch AuthError.unauthorized {
            // Expected
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
    
    func testTokenValidationWithInvalidToken() async throws {
        let invalidToken = AuthToken(accessToken: "definitely_invalid_token")
        
        let isValid = try await authClient.validateToken(invalidToken)
        XCTAssertFalse(isValid)
    }
}
```

## Error Handling

### Enhanced Error Types

AuthKit provides granular error types with HTTP status code mapping for precise error handling.

```swift
import AuthKit

// Handle specific HTTP error types
func handleAuthError(_ error: AuthError) {
    switch error {
    // 401 Unauthorized
    case .unauthorized:
        print("Session expired, redirecting to login")

    // 403 Forbidden
    case .forbidden(let message):
        print("Access denied: \(message ?? "No permission")")

    // 404 Not Found
    case .notFound(let message):
        print("Resource not found: \(message ?? "Not found")")

    // 409 Conflict
    case .conflict(let message):
        print("Conflict: \(message ?? "Resource already exists")")

    // 422 Unprocessable Entity
    case .unprocessableEntity(let errors):
        print("Validation errors:")
        for error in errors {
            print("  - \(error)")
        }

    // 429 Rate Limited
    case .rateLimited(let retryAfter):
        print("Rate limited, retry after \(retryAfter) seconds")

    // Account locked with details
    case .accountLockedWithDetails(let details):
        print("Account locked: \(details.reason ?? "Unknown reason")")
        if let unlockTime = details.unlockTime {
            print("Unlocks at: \(unlockTime)")
        }
        if let remaining = details.timeUntilUnlock {
            print("Unlocks in \(Int(remaining / 60)) minutes")
        }

    // Server errors (5xx)
    case .serverError(let code, let message):
        print("Server error \(code): \(message ?? "Unknown")")

    // Network errors
    case .networkError(let underlyingError):
        print("Network error: \(underlyingError.localizedDescription)")

    default:
        print("Error: \(error.localizedDescription)")
    }
}
```

### Using Error Properties

```swift
import AuthKit

// Check if an error is recoverable
func handleWithRetry(_ error: AuthError) async {
    if error.isRecoverable {
        // Can retry this operation
        if let delay = error.retryDelay {
            print("Retrying after \(delay) seconds...")
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            // Retry the operation
        }
    } else {
        // Non-recoverable, show error to user
        print("Cannot recover from error: \(error.errorDescription ?? "Unknown")")
    }

    // Check HTTP status code for logging
    if let statusCode = error.httpStatusCode {
        print("HTTP Status: \(statusCode)")
    }
}
```

### Account Lockout Handling

```swift
import AuthKit

func handleLoginError(_ error: AuthError) {
    switch error {
    case .accountLockedWithDetails(let details):
        var message = "Your account has been locked"

        if let reason = details.reason {
            message += " due to \(reason)"
        }

        if let attempts = details.failedAttempts, let max = details.maxAttempts {
            message += " (\(attempts)/\(max) failed attempts)"
        }

        if let unlockTime = details.unlockTime {
            let formatter = DateFormatter()
            formatter.timeStyle = .short
            message += ". Try again after \(formatter.string(from: unlockTime))"
        } else {
            message += ". Please contact support."
        }

        showAlert(message)

    case .accountLocked(let message):
        // Legacy account locked error
        showAlert(message ?? "Account locked")

    default:
        break
    }
}
```

### Comprehensive Error Handling

```swift
import AuthKit

class AuthErrorHandler {
    static func handle(_ error: Error, in viewController: UIViewController) {
        let title: String
        let message: String
        let actions: [UIAlertAction]

        switch error {
        case AuthError.invalidCredentials:
            title = "Invalid Credentials"
            message = "Please check your username and password and try again."
            actions = [UIAlertAction(title: "OK", style: .default)]

        case AuthError.unauthorized:
            title = "Unauthorized"
            message = "Your session has expired. Please log in again."
            actions = [
                UIAlertAction(title: "Log In", style: .default) { _ in
                    // Navigate to login screen
                },
                UIAlertAction(title: "Cancel", style: .cancel)
            ]

        case AuthError.forbidden(let serverMessage):
            title = "Access Denied"
            message = serverMessage ?? "You don't have permission to access this resource."
            actions = [UIAlertAction(title: "OK", style: .default)]

        case AuthError.notFound(let serverMessage):
            title = "Not Found"
            message = serverMessage ?? "The requested resource was not found."
            actions = [UIAlertAction(title: "OK", style: .default)]

        case AuthError.conflict(let serverMessage):
            title = "Conflict"
            message = serverMessage ?? "This resource already exists."
            actions = [UIAlertAction(title: "OK", style: .default)]

        case AuthError.unprocessableEntity(let errors):
            title = "Validation Error"
            message = errors.joined(separator: "\n")
            actions = [UIAlertAction(title: "OK", style: .default)]

        case AuthError.accountLockedWithDetails(let details):
            title = "Account Locked"
            message = buildLockMessage(details)
            if details.unlockTime != nil {
                actions = [UIAlertAction(title: "OK", style: .default)]
            } else {
                actions = [
                    UIAlertAction(title: "Contact Support", style: .default) { _ in
                        // Open support
                    },
                    UIAlertAction(title: "Cancel", style: .cancel)
                ]
            }

        case AuthError.rateLimited(let retryAfter):
            title = "Too Many Requests"
            message = "Please wait \(Int(retryAfter)) seconds before trying again."
            actions = [UIAlertAction(title: "OK", style: .default)]

        case AuthError.serverError(let code, let serverMessage):
            title = "Server Error"
            message = handleServerError(code: code, message: serverMessage)
            actions = [UIAlertAction(title: "OK", style: .default)]

        case AuthError.networkError:
            title = "Connection Error"
            message = "Please check your internet connection and try again."
            actions = [
                UIAlertAction(title: "Retry", style: .default) { _ in
                    // Retry the operation
                },
                UIAlertAction(title: "Cancel", style: .cancel)
            ]

        case AuthError.tokenExpired:
            title = "Session Expired"
            message = "Your session has expired. Please log in again."
            actions = [UIAlertAction(title: "Log In", style: .default)]

        default:
            title = "Error"
            message = error.localizedDescription
            actions = [UIAlertAction(title: "OK", style: .default)]
        }

        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        actions.forEach { alert.addAction($0) }

        viewController.present(alert, animated: true)
    }

    private static func buildLockMessage(_ details: AccountLockDetails) -> String {
        var message = details.reason ?? "Your account has been locked"

        if let timeUntilUnlock = details.timeUntilUnlock {
            let minutes = Int(timeUntilUnlock / 60)
            if minutes > 0 {
                message += "\n\nTry again in \(minutes) minute\(minutes == 1 ? "" : "s")."
            } else {
                message += "\n\nTry again in a moment."
            }
        }

        return message
    }

    private static func handleServerError(code: Int, message: String?) -> String {
        switch code {
        case 422:
            return message ?? "The information you provided is invalid. Please check and try again."
        case 423:
            return "Your account has been temporarily locked due to too many failed login attempts. Please try again later."
        case 429:
            return "Too many requests. Please wait a moment and try again."
        case 500...599:
            return "The server is currently experiencing issues. Please try again later."
        default:
            return message ?? "An unexpected error occurred. Please try again."
        }
    }
}

// SwiftUI Error Handling
struct ErrorAlert: ViewModifier {
    @Binding var error: Error?
    
    func body(content: Content) -> some View {
        content
            .alert("Error", isPresented: .constant(error != nil)) {
                Button("OK") {
                    error = nil
                }
            } message: {
                if let error = error {
                    Text(errorMessage(for: error))
                }
            }
    }
    
    private func errorMessage(for error: Error) -> String {
        switch error {
        case AuthError.invalidCredentials:
            return "Invalid username or password. Please try again."
        case AuthError.unauthorized:
            return "Your session has expired. Please log in again."
        case AuthError.serverError(let code, let message):
            return serverErrorMessage(code: code, message: message)
        case AuthError.networkError:
            return "Please check your internet connection and try again."
        default:
            return error.localizedDescription
        }
    }
    
    private func serverErrorMessage(code: Int, message: String?) -> String {
        switch code {
        case 422:
            return "Please check your information and try again."
        case 423:
            return "Account temporarily locked. Please try again later."
        case 429:
            return "Too many requests. Please wait and try again."
        default:
            return message ?? "Server error occurred. Please try again."
        }
    }
}

extension View {
    func errorAlert(_ error: Binding<Error?>) -> some View {
        modifier(ErrorAlert(error: error))
    }
}
```

## Complete Applications

For complete, working applications, see the Examples directory:

### 1. AuthKitExample (SwiftUI App)
- **Location**: `Examples/AuthKitExample/`
- **Features**: Complete iOS/macOS app with authentication flows
- **Includes**: Login, registration, profile management, admin dashboard

### 2. AuthCLI (Command Line Tool)
- **Location**: `Examples/AuthCLI/`
- **Features**: Interactive CLI for testing authentication
- **Includes**: All AuthKit operations in command-line interface

### 3. VaporAuthExample (Server Integration)
- **Location**: `Examples/VaporAuthExample/`
- **Features**: Server-side Swift integration with Vapor
- **Includes**: Middleware, route protection, token validation

These examples demonstrate real-world usage patterns and can serve as starting points for your own applications.

---

For more information, see the [main README](../README.md) and [API Reference](./API_REFERENCE.md).