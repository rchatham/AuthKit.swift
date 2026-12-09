import SwiftUI
import AuthKit
import AuthKitUI

struct LandingView: View {
    @ObservedObject var viewModel: AuthViewModel
    @ObservedObject private var configManager = AuthConfigurationManager.shared
    @State private var showingAuth = false
    @State private var authStartsWithRegister = false
    @State private var authCompleted = false
    @State private var showingConfigurationView = false
    
    var body: some View {
        #if os(macOS)
        // Use the new macOS login view directly
        if case .unauthenticated = viewModel.authState {
            MacOSLoginView(viewModel: viewModel)
                .toolbar {
                    ToolbarItem(placement: .automatic) {
                        Button(action: {
                            showingConfigurationView = true
                        }) {
                            Image(systemName: "gear")
                        }
                    }
                }
                .sheet(isPresented: $showingConfigurationView) {
                    AuthConfigurationView(viewModel: viewModel)
                }
        } else {
            NavigationView {
                iOSLayout
                .toolbar {
                    ToolbarItem(placement: .automatic) {
                        Button(action: {
                            showingConfigurationView = true
                        }) {
                            Image(systemName: "gear")
                        }
                    }
                }
            }
            .sheet(isPresented: $showingConfigurationView) {
                AuthConfigurationView(viewModel: viewModel)
            }
        }
        #else
        NavigationView {
            iOSLayout
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    Button(action: {
                        showingConfigurationView = true
                    }) {
                        Image(systemName: "gear")
                    }
                }
            }
        }
        .sheet(isPresented: $showingAuth) {
            AuthContentView(
                viewModel: viewModel,
                configuration: AuthUIConfiguration(
                    appTitle: "AuthKit Example",
                    primaryColor: .blue,
                    logoSystemName: "lock.shield",
                    showTokenInfo: true,
                    startsWithRegister: authStartsWithRegister,
                    completionBehavior: configManager.postLoginBehavior.authCompletionBehavior,
                    isModal: true
                )
            )
            .onDisappear {
                print("🚪 LandingView: Auth modal dismissed")
                print("🚪 LandingView: Current auth state: \(viewModel.authState)")
                print("🚪 LandingView: ViewModel ID: \(ObjectIdentifier(viewModel))")
                
                // Check if authentication was successful
                if case .authenticated = viewModel.authState {
                    authCompleted = true
                }
            }
        }
        .sheet(isPresented: $showingConfigurationView) {
            AuthConfigurationView(viewModel: viewModel)
        }
        #endif
    }
    
    private var iOSLayout: some View {
        VStack(spacing: 30) {
            Spacer()
            
            // App branding
            VStack(spacing: 16) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 80))
                    .foregroundColor(.blue)
                
                Text("AuthKit Example")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                
                Text("Secure authentication made simple")
                    .font(.title2)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
            
            Spacer()
            
            // Feature highlights
            VStack(spacing: 16) {
                FeatureRow(icon: "person.badge.key", text: "Secure Login & Registration")
                FeatureRow(icon: "shield.checkered", text: "Protected Content")
                FeatureRow(icon: "person.circle", text: "Profile Management")
                FeatureRow(icon: "gear", text: "Configurable Settings")
            }
            .padding()
            .background(Color.gray.opacity(0.1))
            .cornerRadius(12)
            .padding(.horizontal)
            
            Spacer()
            
            // Action buttons
            VStack(spacing: 16) {
                Button(action: {
                    print("🚀 LandingView: Login button tapped")
                    print("🚀 LandingView: ViewModel ID: \(ObjectIdentifier(viewModel))")
                    print("🚀 LandingView: Current auth state: \(viewModel.authState)")
                    authStartsWithRegister = false
                    showingAuth = true
                }) {
                    Text("Login")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue)
                        .cornerRadius(12)
                }
                
                Button(action: {
                    authStartsWithRegister = true
                    showingAuth = true
                }) {
                    Text("Sign Up")
                        .font(.headline)
                        .foregroundColor(.blue)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue.opacity(0.1))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.blue, lineWidth: 2)
                        )
                        .cornerRadius(12)
                }
            }
            .padding(.horizontal)
            
            Spacer()
        }
    }
}

struct FeatureRow: View {
    let icon: String
    let text: String
    
    var body: some View {
        HStack {
            Image(systemName: icon)
                .foregroundColor(.blue)
                .frame(width: 24)
            
            Text(text)
                .font(.body)
            
            Spacer()
        }
    }
}

#Preview {
    let config = try! AuthConfig(
        baseURL: URL(string: "https://example.com")!,
        endpoints: .default
    )
    let client = AuthClient(config: config)
    let manager = AuthManager(client: client, storage: KeychainTokenStorage())
    let viewModel = AuthViewModel(authManager: manager)
    
    LandingView(viewModel: viewModel)
}
