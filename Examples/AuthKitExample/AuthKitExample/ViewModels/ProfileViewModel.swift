import Foundation
import Combine
import AuthKit
import AuthKitUI

@MainActor
class ProfileViewModel: ObservableObject {
    @Published var userProfile: UserProfile?
    @Published var users: [UserProfile] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    
    private let profileService: ProfileService
    private let authViewModel: AuthViewModel
    private var cancellables = Set<AnyCancellable>()
    
    var currentToken: AuthToken? {
        authViewModel.currentToken
    }
    
    var isAuthenticated: Bool {
        if case .authenticated = authViewModel.authState {
            return true
        }
        return false
    }
    
    init(profileService: ProfileService, authViewModel: AuthViewModel) {
        self.profileService = profileService
        self.authViewModel = authViewModel
        
        // Automatically load profile when authenticated
        authViewModel.$authState
            .sink { [weak self] authState in
                Task { @MainActor in
                    switch authState {
                    case .authenticated:
                        await self?.loadProfile()
                    case .unauthenticated, .loading:
                        self?.userProfile = nil
                        self?.users = []
                        self?.errorMessage = nil
                    }
                }
            }
            .store(in: &cancellables)
    }
    
    func loadProfile() async {
        guard let token = currentToken else {
            errorMessage = "No authentication token available"
            return
        }
        
        isLoading = true
        errorMessage = nil
        
        do {
            userProfile = try await profileService.getProfile(token: token)
        } catch {
            errorMessage = error.localizedDescription
            userProfile = nil
        }
        
        isLoading = false
    }
    
    func loadUsers() async {
        guard let token = currentToken else {
            errorMessage = "No authentication token available"
            return
        }
        
        isLoading = true
        errorMessage = nil
        
        do {
            users = try await profileService.listUsers(token: token)
        } catch {
            errorMessage = error.localizedDescription
            users = []
        }
        
        isLoading = false
    }
    
    func refreshProfile() {
        Task {
            await loadProfile()
        }
    }
    
    func refreshUsers() {
        Task {
            await loadUsers()
        }
    }
}
