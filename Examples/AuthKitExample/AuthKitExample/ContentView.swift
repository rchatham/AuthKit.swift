import SwiftUI
import AuthKit
import AuthKitUI

struct ContentView: View {
    @StateObject private var configManager = AuthConfigurationManager.shared
    @StateObject private var viewModel: AuthViewModel
    @State private var showingConfigurationView = false
    @State private var showingProtectedContent = false
    @State private var showingProfile = false
    
    init() {
        // IMPORTANT: We're creating a single AuthManager instance that will be shared
        let config = AuthConfigurationManager.shared.currentConfig
        let client = AuthClient(config: config)
        let authManager = AuthManager(client: client, storage: KeychainTokenStorage())
        _viewModel = StateObject(wrappedValue: AuthViewModel(authManager: authManager))
        
        print("🚀 ContentView init: Created AuthViewModel with:")
        print("   - Config URL: \(config.baseURL)")
        print("   - AuthManager ID: \(ObjectIdentifier(authManager))")
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                    switch viewModel.authState {
                    case .unauthenticated:
                        LandingView(viewModel: viewModel)
                            .onAppear {
                                print("🔵 ContentView: Showing LandingView (unauthenticated)")
                            }
                    case .authenticated:
                        authenticatedContent
                            .onAppear {
                                print("🟢 ContentView: Showing authenticated content")
                            }
                    case .loading:
                        ProgressView("Loading...")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .onAppear {
                                print("🟡 ContentView: Showing loading state")
                            }
                    }
                }
            }
            .onReceive(viewModel.$authState) { newState in
                print("🔄 ContentView: Auth state updated to \(newState)")
                print("🔄 ContentView: ViewModel instance: \(ObjectIdentifier(viewModel))")
                print("🔄 ContentView: AuthManager instance: \(ObjectIdentifier(viewModel.authManager))")
            }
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
        .sheet(isPresented: $showingProtectedContent) {
            ProtectedContentView(viewModel: viewModel)
        }
        .sheet(isPresented: $showingProfile) {
            ProfileView(
                authViewModel: viewModel,
                profileService: ProfileService(baseURL: configManager.currentConfig.baseURL)
            )
        }
    }
    
    private var authenticatedContent: some View {
        Group {
            switch configManager.postLoginBehavior {
            case .customDashboard:
                CustomDashboardView(viewModel: viewModel)
            case .defaultDashboard:
                AuthDashboardView(viewModel: viewModel, configuration: AuthUIConfiguration())
            case .noConfirmation:
                authenticatedView
            }
        }
    }
    
    private var authenticatedView: some View {
        VStack(spacing: 20) {
            Text("Welcome!")
                .font(.largeTitle)
                .fontWeight(.bold)
                .padding(.top)
            
            Text("You are successfully authenticated")
                .font(.body)
                .foregroundColor(.secondary)
            
            // Demo buttons
            VStack(spacing: 12) {
                #if os(macOS)
                Button(action: {
                    showingProfile = true
                }) {
                    HStack {
                        Image(systemName: "person.circle.fill")
                        Text("View Profile")
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                
                Button(action: {
                    showingProtectedContent = true
                }) {
                    HStack {
                        Image(systemName: "lock.shield.fill")
                        Text("Show Protected Content")
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(.green)

                Button(action: {
                    viewModel.logout()
                }) {
                    HStack {
                        Image(systemName: "arrow.backward.circle.fill")
                        Text("Logout")
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(.red)
                #else
                Button("View Profile") {
                    showingProfile = true
                }
                .foregroundColor(.white)
                .padding()
                .background(Color.blue)
                .cornerRadius(8)
                
                Button("Show Protected Content") {
                    showingProtectedContent = true
                }
                .foregroundColor(.white)
                .padding()
                .background(Color.green)
                .cornerRadius(8)

                Button("Logout") {
                    viewModel.logout()
                }
                .foregroundColor(.white)
                .padding()
                .background(Color.red)
                .cornerRadius(8)
                #endif
            }
            .padding()
            
            Spacer()
        }
        .navigationTitle("Welcome")
    }
    
}

#if DEBUG
struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
#endif
