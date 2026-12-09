import SwiftUI
import AuthKit

@available(iOS 15.0, macOS 12.0, *)
public struct AuthContentView: View {
    @ObservedObject private var viewModel: AuthViewModel
    @Environment(\.presentationMode) private var presentationMode
    private let configuration: AuthUIConfiguration
    
    public init(authManager: AuthManager, configuration: AuthUIConfiguration = .default) {
        self.viewModel = AuthViewModel(authManager: authManager)
        self.configuration = configuration
    }
    
    public init(viewModel: AuthViewModel, configuration: AuthUIConfiguration = .default) {
        self.viewModel = viewModel
        self.configuration = configuration
    }
    
    public var body: some View {
        Group {
            switch viewModel.authState {
            case .unauthenticated:
                AuthLoginView(viewModel: viewModel, configuration: configuration)
            case .authenticated:
                authenticatedContent
            case .loading:
                AuthLoadingView(configuration: configuration)
            }
        }
        .onAppear {
            viewModel.checkAuthState()
        }
    }
    
    @ViewBuilder
    private var authenticatedContent: some View {
        switch configuration.completionBehavior {
        case .showDashboard:
            AuthDashboardView(viewModel: viewModel, configuration: configuration)
        case .dismissModal:
            if configuration.isModal {
                // For modal presentation, we need to ensure the parent view
                // has time to react to the auth state change before dismissing
                dismissalView
                    .onAppear {
                        // Force a small delay to ensure state propagation
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            // This ensures the parent ContentView has updated
                        }
                    }
            } else {
                AuthDashboardView(viewModel: viewModel, configuration: configuration)
            }
        case .custom(let customViewBuilder):
            customViewBuilder()
        }
    }
    
    private var dismissalView: some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 60))
                .foregroundColor(.green)
            
            Text("Authentication Successful!")
                .font(.title2)
                .fontWeight(.semibold)
            
            Text("You have been successfully authenticated.")
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            
            Button("Continue") {
                // Small delay to ensure state has propagated to parent views
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    presentationMode.wrappedValue.dismiss()
                }
            }
            .padding()
            .background(configuration.primaryColor)
            .foregroundColor(.white)
            .cornerRadius(8)
        }
        .padding()
        .onAppear {
            
            // Auto-dismiss after a delay to give the parent view time to update
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                presentationMode.wrappedValue.dismiss()
            }
        }
    }
}

@available(iOS 15.0, macOS 12.0, *)
public struct AuthLoadingView: View {
    private let configuration: AuthUIConfiguration
    
    public init(configuration: AuthUIConfiguration = .default) {
        self.configuration = configuration
    }
    
    public var body: some View {
        VStack(spacing: 20) {
            ProgressView()
                .scaleEffect(1.5)
                .accentColor(configuration.primaryColor)
            
            Text("Loading...")
                .font(.title)
                .foregroundColor(.secondary)
        }
    }
}

#if DEBUG
@available(iOS 15.0, macOS 12.0, *)
struct AuthContentView_Previews: PreviewProvider {
    static var previews: some View {
        let config = try! AuthConfig(
            baseURL: URL(string: "https://example.com")!,
            endpoints: .default
        )
        let client = AuthClient(config: config)
        let manager = AuthManager(client: client, storage: KeychainTokenStorage())
        
        AuthContentView(authManager: manager)
    }
}
#endif