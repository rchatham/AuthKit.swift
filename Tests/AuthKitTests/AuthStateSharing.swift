import XCTest
import AuthKit
import AuthKitUI
import Combine

@available(iOS 13.0, macOS 10.15, *)
final class AuthStateSharingTests: XCTestCase {
    var cancellables = Set<AnyCancellable>()
    
    @MainActor
    func testAuthStateSharedBetweenViewModels() async throws {
        // Create a shared AuthManager instance
        let config = try AuthConfig(
            baseURL: URL(string: "https://test.com")!,
            endpoints: .default
        )
        let mockClient = MockNetworkClient()
        let authClient = AuthClient(config: config, networkClient: mockClient)
        let authManager = AuthManager(client: authClient, storage: InMemoryTokenStorage())
        
        // Create two ViewModels sharing the same AuthManager
        let viewModel1 = AuthViewModel(authManager: authManager)
        let viewModel2 = AuthViewModel(authManager: authManager)
        
        // Track state changes
        var viewModel1States: [String] = []
        var viewModel2States: [String] = []
        
        viewModel1.$authState
            .sink { state in
                viewModel1States.append("\(state)")
                print("ViewModel1 state: \(state)")
            }
            .store(in: &cancellables)
            
        viewModel2.$authState
            .sink { state in
                viewModel2States.append("\(state)")
                print("ViewModel2 state: \(state)")
            }
            .store(in: &cancellables)
        
        // Setup mock response for login (using standard OAuth format)
        mockClient.standardTokenResponse = TokenResponseData(
            accessToken: "test-token-123",
            refreshToken: nil,
            tokenType: "Bearer",
            expiresIn: 3600,
            scope: nil
        )
        
        // Perform login through viewModel1
        print("Logging in through viewModel1...")
        viewModel1.login(email: "test@example.com", password: "password")
        
        // Wait for async operations
        try await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
        
        // Check that both ViewModels reflect the authenticated state
        print("Final states:")
        print("ViewModel1: \(viewModel1.authState)")
        print("ViewModel2: \(viewModel2.authState)")
        
        // Both should be authenticated
        XCTAssertTrue(viewModel1States.contains(where: { $0.contains("authenticated") }), 
                     "ViewModel1 should have reached authenticated state")
        XCTAssertTrue(viewModel2States.contains(where: { $0.contains("authenticated") }), 
                     "ViewModel2 should have reached authenticated state")
        
        // Final state should be authenticated for both
        if case .authenticated = viewModel1.authState {
            // Success
        } else {
            XCTFail("ViewModel1 should be in authenticated state")
        }
        
        if case .authenticated = viewModel2.authState {
            // Success
        } else {
            XCTFail("ViewModel2 should be in authenticated state")
        }
    }
    
    @MainActor
    func testAuthManagerStatePublishing() async throws {
        // Create AuthManager
        let config = try AuthConfig(
            baseURL: URL(string: "https://test.com")!,
            endpoints: .default
        )
        let mockClient = MockNetworkClient()
        let authClient = AuthClient(config: config, networkClient: mockClient)
        let authManager = AuthManager(client: authClient, storage: InMemoryTokenStorage())
        
        // Track state changes directly from AuthManager
        var authStates: [String] = []
        
        authManager.$authState
            .sink { state in
                authStates.append("\(state)")
                print("AuthManager state changed: \(state)")
            }
            .store(in: &cancellables)
        
        // Setup mock response (using standard OAuth format)
        mockClient.standardTokenResponse = TokenResponseData(
            accessToken: "test-token-123",
            refreshToken: nil,
            tokenType: "Bearer",
            expiresIn: 3600,
            scope: nil
        )
        
        // Perform login
        print("Performing login...")
        let credentials = AuthCredentials(username: "test@example.com", password: "password")
        try await authManager.login(credentials: credentials)
        
        // Check states
        print("All auth states: \(authStates)")
        
        // Should have transitioned through loading to authenticated
        XCTAssertTrue(authStates.contains(where: { $0.contains("loading") }), 
                     "Should have loading state")
        XCTAssertTrue(authStates.contains(where: { $0.contains("authenticated") }), 
                     "Should have authenticated state")
    }
}

// Mock token storage for testing
