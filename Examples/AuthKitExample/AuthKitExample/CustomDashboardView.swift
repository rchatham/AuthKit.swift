import SwiftUI
import AuthKit
import AuthKitUI

struct CustomDashboardView: View {
    @ObservedObject var viewModel: AuthViewModel
    @State private var showingConfigurationView = false

    @Environment(\.colorScheme) var colorScheme

    private var textFieldBackground: Color {
        colorScheme == .dark ? Color(white: 0.2) : Color(white: 0.97)
    }

    private var borderColor: Color {
        colorScheme == .dark ? Color(white: 0.3) : Color(white: 0.85)
    }

    var body: some View {
#if os(iOS)
        layout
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
#else
        layout
            .overlay(
                // Settings gear button in top-right corner
                Button(action: {
                    showingConfigurationView = true
                }) {
                    Image(systemName: "gear")
                        .font(.system(size: 20))
                        .foregroundColor(.secondary)
                        .frame(width: 40, height: 40)
                        .background(textFieldBackground)
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .stroke(borderColor, lineWidth: 1)
                        )
                }
                    .buttonStyle(PlainButtonStyle())
                    .padding()
                    .help("Configure Settings"),
                alignment: .topTrailing
            )
            .sheet(isPresented: $showingConfigurationView) {
                AuthConfigurationView(viewModel: viewModel)
            }
#endif
    }
    
    private var layout: some View {
        VStack(spacing: 20) {
            Image(systemName: "sparkles")
                .font(.system(size: 50))
                .foregroundColor(.blue)
            
            Text("Custom Dashboard")
                .font(.largeTitle)
                .fontWeight(.bold)
            
            Text("This is a custom completion view that shows instead of the default dashboard.")
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            
            VStack(spacing: 8) {
                Text("Available Features:")
                    .font(.headline)
                
                HStack {
                    Image(systemName: "person.circle")
                    Text("User Profile Integration")
                }
                
                HStack {
                    Image(systemName: "shield.checkered")
                    Text("Protected Content Views")
                }
                
                HStack {
                    Image(systemName: "eye.slash")
                    Text("Auth-Protected Properties")
                }
                
                HStack {
                    Image(systemName: "gear")
                    Text("Configurable Behaviors")
                }
            }
            .padding()
            .background(Color.blue.opacity(0.1))
            .cornerRadius(8)
            
            Spacer()
            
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
        }
        .padding()
//        .navigationTitle("Custom Dashboard")
    }
}

struct FeatureCard: View {
    let icon: String
    let title: String
    let subtitle: String
    
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundColor(.blue)
                .frame(height: 24)
            
            VStack(spacing: 2) {
                Text(title)
                    .font(.caption)
                    .fontWeight(.medium)
                    .multilineTextAlignment(.center)
                
                Text(subtitle)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

#Preview {
    let config = AuthConfigurationManager.shared.currentConfig
    let client = AuthClient(config: config)
    let authManager = AuthManager(client: client, storage: KeychainTokenStorage())
    let viewModel = AuthViewModel(authManager: authManager)
    return CustomDashboardView(viewModel: viewModel)
}
