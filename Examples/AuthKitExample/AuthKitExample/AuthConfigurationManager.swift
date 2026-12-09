import Foundation
import SwiftUI
import AuthKit
import AuthKitUI

enum PostLoginBehavior: String, CaseIterable {
    case customDashboard = "custom"
    case defaultDashboard = "default" 
    case noConfirmation = "none"
    
    var displayName: String {
        switch self {
        case .customDashboard:
            return "Custom Dashboard"
        case .defaultDashboard:
            return "Default Dashboard"
        case .noConfirmation:
            return "No Confirmation"
        }
    }
    
    var authCompletionBehavior: AuthCompletionBehavior {
        switch self {
        case .customDashboard:
            return .dismissModal // Let the main app show CustomDashboardView
        case .defaultDashboard:
            return .dismissModal // Let the main app show AuthDashboardView  
        case .noConfirmation:
            return .dismissModal
        }
    }
}

class AuthConfigurationManager: ObservableObject {
    static let shared = AuthConfigurationManager()
    
    @Published var currentConfig: AuthConfig
    @Published var postLoginBehavior: PostLoginBehavior = .customDashboard
    
    private let defaults = UserDefaults.standard
    
    private enum Keys {
        static let baseURL = "authkit_base_url"
        static let loginEndpoint = "authkit_login_endpoint"
        static let registerEndpoint = "authkit_register_endpoint"
        static let refreshEndpoint = "authkit_refresh_endpoint"
        static let logoutEndpoint = "authkit_logout_endpoint"
        static let validateEndpoint = "authkit_validate_endpoint"
        static let postLoginBehavior = "authkit_post_login_behavior"
    }
    
    private init() {
        // Load saved configuration or use defaults
        let baseURLString = defaults.string(forKey: Keys.baseURL) ?? "http://localhost:4567"
        let baseURL = URL(string: baseURLString) ?? URL(string: "http://localhost:4567")!

        let endpoints = AuthEndpoints(
            login: defaults.string(forKey: Keys.loginEndpoint) ?? "/login",
            register: defaults.string(forKey: Keys.registerEndpoint) ?? "/register",
            refresh: defaults.string(forKey: Keys.refreshEndpoint) ?? "/refresh",
            logout: defaults.string(forKey: Keys.logoutEndpoint) ?? "/logout",
            validate: defaults.string(forKey: Keys.validateEndpoint) ?? "/verify"
        )

        // Use TestServerConfiguration's response mapping to properly parse the server's response format
        self.currentConfig = try! AuthConfig(
            baseURL: baseURL,
            endpoints: endpoints,
            responseMapping: TestServerConfiguration.responseMapping
        )
        
        // Load post-login behavior
        if let behaviorString = defaults.string(forKey: Keys.postLoginBehavior),
           let behavior = PostLoginBehavior(rawValue: behaviorString) {
            self.postLoginBehavior = behavior
        }
    }
    
    func updateConfig(_ config: AuthConfig) {
        currentConfig = config
        saveToUserDefaults(config)
    }
    
    func updatePostLoginBehavior(_ behavior: PostLoginBehavior) {
        postLoginBehavior = behavior
        defaults.set(behavior.rawValue, forKey: Keys.postLoginBehavior)
    }
    
    private func saveToUserDefaults(_ config: AuthConfig) {
        defaults.set(config.baseURL.absoluteString, forKey: Keys.baseURL)
        defaults.set(config.endpoints.login, forKey: Keys.loginEndpoint)
        defaults.set(config.endpoints.register, forKey: Keys.registerEndpoint)
        defaults.set(config.endpoints.refresh, forKey: Keys.refreshEndpoint)
        defaults.set(config.endpoints.logout, forKey: Keys.logoutEndpoint)
        defaults.set(config.endpoints.validate, forKey: Keys.validateEndpoint)
    }
    
    func resetToDefaults() {
        let config = try! AuthConfig(
            baseURL: URL(string: "http://localhost:4567")!,
            endpoints: TestServerConfiguration.endpoints,
            responseMapping: TestServerConfiguration.responseMapping
        )
        updateConfig(config)
    }

    func setTestServerDefaults() {
        let config = try! AuthConfig(
            baseURL: URL(string: "http://localhost:4567")!,
            endpoints: TestServerConfiguration.endpoints,
            responseMapping: TestServerConfiguration.responseMapping
        )
        updateConfig(config)
    }

    func setProductionServerDefaults() {
        let config = try! TestServerConfiguration.config()
        updateConfig(config)
    }
}
