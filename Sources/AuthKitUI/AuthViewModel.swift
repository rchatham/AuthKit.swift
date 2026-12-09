import AuthKit
import Combine
import Foundation

@MainActor
public class AuthViewModel: ObservableObject {
    @Published public var authState: AuthState = .unauthenticated
    @Published public var isLoading = false
    @Published public var errorMessage: String?

    public let authManager: AuthManager
    private var cancellables = Set<AnyCancellable>()

    public var currentToken: AuthToken? {
        if case .authenticated(let token) = authState {
            return token
        }
        return nil
    }

    public var userId: String? {
        currentToken?.userId
    }

    public init(authManager: AuthManager) {
        self.authManager = authManager

        authManager.$authState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                self?.authState = state
                if case .loading = state {
                    self?.isLoading = true
                } else {
                    self?.isLoading = false
                }
            }
            .store(in: &cancellables)
    }

    public func login(email: String, password: String) {
        errorMessage = nil
        isLoading = true

        Task {
            do {
                let credentials = AuthCredentials(username: email, password: password)
                try await authManager.login(credentials: credentials)
            } catch {
                authManager.logger.log(
                    .error,
                    category: "ui",
                    message: "login failed (\(String(reflecting: type(of: error))))"
                )
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                    self.isLoading = false
                }
            }
        }
    }

    public func register(email: String, password: String) {
        errorMessage = nil
        isLoading = true

        Task {
            do {
                let registration = AuthRegistration(username: email, email: email, password: password)
                try await authManager.register(registration: registration)
            } catch {
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                    self.isLoading = false
                }
            }
        }
    }

    public func logout() {
        Task {
            do {
                try await authManager.logout()
            } catch {
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }

    public func checkAuthState() {
        Task {
            do {
                _ = try await authManager.validateCurrentToken()
            } catch {
                // Token validation failed, user remains unauthenticated
            }
        }
    }
}