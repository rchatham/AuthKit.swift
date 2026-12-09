import SwiftUI
import AuthKit

#if canImport(UIKit)
import UIKit
#endif

@available(iOS 15.0, macOS 12.0, *)
public struct AuthDashboardView: View {
    @ObservedObject var viewModel: AuthViewModel
    private let configuration: AuthUIConfiguration
    
    public init(viewModel: AuthViewModel, configuration: AuthUIConfiguration = .default) {
        self.viewModel = viewModel
        self.configuration = configuration
    }
    
    public var body: some View {
        VStack(spacing: 24) {
                Image(systemName: "checkmark.shield")
                    .font(.system(size: 60))
                    .foregroundColor(.green)
                
                Text("Welcome!")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                
                Text("You are successfully authenticated")
                    .font(.title2)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                
                if configuration.showTokenInfo, let token = viewModel.currentToken {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Token Info:")
                            .font(.headline)
                        
                        Text("Access Token: \(String(token.accessToken.prefix(20)))...")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        if let refreshToken = token.refreshToken {
                            Text("Refresh Token: \(String(refreshToken.prefix(20)))...")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        
                        Text("Token Type: \(token.tokenType)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        if let scope = token.scope {
                            Text("Scope: \(scope)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding()
                    .background(Color.gray.opacity(0.1))
                    .cornerRadius(8)
                }
                
                Spacer()
                
                Button(action: {
                    viewModel.logout()
                }) {
                    Text("Logout")
                        .frame(maxWidth: .infinity)
                        .padding()
                        #if os(iOS)
                        .background(Color.red)
                        .foregroundColor(.white)
                        .cornerRadius(8)
                        #endif
                }
                .padding(.horizontal)
                #if os(macOS)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(.red)
                #endif
        }
        .padding()
        .navigationTitle("Dashboard")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
