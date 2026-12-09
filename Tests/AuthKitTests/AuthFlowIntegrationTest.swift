import XCTest
import SwiftUI
import AuthKit
import AuthKitUI
import Combine

@available(iOS 13.0, macOS 10.15, *)
final class AuthFlowIntegrationTest: XCTestCase {
    var cancellables = Set<AnyCancellable>()
    
    @MainActor
    func testModalAuthFlowStateTransition() async throws {
        // This test simulates the exact scenario in the bug:
        // 1. ContentView creates AuthViewModel with AuthManager
        // 2. LandingView presents AuthContentView in a modal, passing the same viewModel
        // 3. User logs in successfully in the modal
        // 4. Modal dismisses
        // 5. ContentView should show authenticated content
        
        // Setup
        let config = try AuthConfig(
            baseURL: URL(string: "https://test.com")!,
            endpoints: .default
        )
        let mockClient = MockNetworkClient()
        let authClient = AuthClient(config: config, networkClient: mockClient)
        let authManager = AuthManager(client: authClient, storage: InMemoryTokenStorage())
        
        // Simulate ContentView creating the viewModel
        let contentViewViewModel = AuthViewModel(authManager: authManager)
        
        // Track state changes
        var stateChanges: [String] = []
        contentViewViewModel.$authState
            .sink { state in
                stateChanges.append("ContentView: \(state)")
                print("📱 \(stateChanges.last!)")
            }
            .store(in: &cancellables)
        
        // Initial state should be unauthenticated
        XCTAssertTrue(stateChanges.contains("ContentView: unauthenticated"))
        
        // Setup mock response for successful login (using standard OAuth format)
        mockClient.standardTokenResponse = TokenResponseData(
            accessToken: "test-token-123",
            refreshToken: nil,
            tokenType: "Bearer",
            expiresIn: 3600,
            scope: nil
        )
        
        // Simulate login happening in the modal
        print("🔐 Simulating login in modal...")
        let credentials = AuthCredentials(username: "test@example.com", password: "password")
        try await authManager.login(credentials: credentials)
        
        // Wait for state propagation
        try await Task.sleep(nanoseconds: 100_000_000) // 0.1 seconds
        
        // Check final state
        print("📊 Final state changes: \(stateChanges)")
        
        // The ContentView's viewModel should now show authenticated
        if case .authenticated = contentViewViewModel.authState {
            print("✅ ContentView correctly shows authenticated state")
        } else {
            XCTFail("❌ ContentView is still showing: \(contentViewViewModel.authState)")
        }
        
        // Verify state transitions occurred
        XCTAssertTrue(stateChanges.contains(where: { $0.contains("loading") }), 
                     "Should have transitioned through loading state")
        XCTAssertTrue(stateChanges.contains(where: { $0.contains("authenticated") }), 
                     "Should have reached authenticated state")
    }
    
    @MainActor
    func testAuthManagerLoadStoredToken() async throws {
        // Test that AuthManager loads stored token on initialization
        let config = try AuthConfig(
            baseURL: URL(string: "https://test.com")!,
            endpoints: .default
        )
        let mockClient = MockNetworkClient()
        let authClient = AuthClient(config: config, networkClient: mockClient)
        let storage = InMemoryTokenStorage()
        
        // Pre-store a token
        let storedToken = AuthToken(
            accessToken: "stored-token",
            refreshToken: nil,
            tokenType: "Bearer"
        )
        try await storage.store(storedToken)
        
        // Create AuthManager - it should load the stored token
        let authManager = AuthManager(client: authClient, storage: storage)
        
        // Give it time to load
        try await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
        
        // Check state
        if case .authenticated(let token) = authManager.authState {
            XCTAssertEqual(token.accessToken, "stored-token")
            print("✅ AuthManager correctly loaded stored token")
        } else {
            XCTFail("❌ AuthManager did not load stored token, state: \(authManager.authState)")
        }
    }
}