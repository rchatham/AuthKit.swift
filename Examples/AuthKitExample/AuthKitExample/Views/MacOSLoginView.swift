import SwiftUI
import AuthKit
import AuthKitUI

struct MacOSLoginView: View {
    @ObservedObject var viewModel: AuthViewModel
    @State private var email = ""
    @State private var password = ""
    @State private var isRegister = false
    @State private var rememberMe = false
    @State private var showPassword = false
    @State private var showingConfigurationView = false
    
    private let primaryColor = Color.blue
    
    @Environment(\.colorScheme) var colorScheme
    
    private var backgroundColor: Color {
        colorScheme == .dark ? Color(white: 0.1) : Color(white: 0.95)
    }
    
    private var secondaryBackgroundColor: Color {
        colorScheme == .dark ? Color(white: 0.15) : Color.white
    }
    
    private var textFieldBackground: Color {
        colorScheme == .dark ? Color(white: 0.2) : Color(white: 0.97)
    }
    
    private var borderColor: Color {
        colorScheme == .dark ? Color(white: 0.3) : Color(white: 0.85)
    }
    
    var body: some View {
        HStack(spacing: 0) {
            // Left side - Information and branding
            leftPanel
            
            // Right side - Login form
            rightPanel
        }
        .frame(minWidth: 900, minHeight: 600)
        .background(backgroundColor)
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
    }
    
    private var leftPanel: some View {
        VStack(spacing: 30) {
            Spacer()
            
            // Logo and branding
            VStack(spacing: 20) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 100))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [primaryColor, primaryColor.opacity(0.7)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .shadow(color: primaryColor.opacity(0.3), radius: 20, x: 0, y: 10)
                
                Text("AuthKit Example")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                
                Text("Secure authentication made simple")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            
            // Feature list
            VStack(alignment: .leading, spacing: 20) {
                FeatureItem(
                    icon: "checkmark.shield",
                    title: "Secure Authentication",
                    description: "Industry-standard security protocols"
                )
                
                FeatureItem(
                    icon: "person.2.circle",
                    title: "User Management",
                    description: "Easy profile and account management"
                )
                
                FeatureItem(
                    icon: "key.fill",
                    title: "Token Management",
                    description: "Automatic token refresh and storage"
                )
            }
            .padding(.horizontal, 40)
            
            Spacer()
            
            // Footer
            Text("Powered by AuthKit")
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(backgroundColor)
    }
    
    private var rightPanel: some View {
        VStack {
            Spacer()
            
            VStack(spacing: 30) {
                // Form title
                VStack(spacing: 8) {
                    Text(isRegister ? "Create Account" : "Welcome Back")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(.primary)
                    
                    Text(isRegister ? "Sign up to get started" : "Sign in to your account")
                        .font(.system(size: 16))
                        .foregroundColor(.secondary)
                }
                
                // Form fields
                VStack(spacing: 20) {
                    // Email field
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Email")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.secondary)
                        
                        TextField("you@example.com", text: $email)
                            .textFieldStyle(PlainTextFieldStyle())
                            .padding(12)
                            .background(textFieldBackground)
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(borderColor, lineWidth: 1)
                            )
                    }
                    
                    // Password field
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Password")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.secondary)
                        
                        HStack {
                            if showPassword {
                                TextField("Enter your password", text: $password)
                                    .textFieldStyle(PlainTextFieldStyle())
                            } else {
                                SecureField("Enter your password", text: $password)
                                    .textFieldStyle(PlainTextFieldStyle())
                            }
                            
                            Button(action: { showPassword.toggle() }) {
                                Image(systemName: showPassword ? "eye.slash" : "eye")
                                    .foregroundColor(.secondary)
                                    .frame(width: 20, height: 20)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                        .padding(12)
                        .background(textFieldBackground)
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(borderColor, lineWidth: 1)
                        )
                    }
                    
                    // Remember me & Forgot password
                    HStack {
                        Toggle(isOn: $rememberMe) {
                            Text("Remember me")
                                .font(.system(size: 14))
                                .foregroundColor(.secondary)
                        }
                        .toggleStyle(CheckboxToggleStyle())
                        
                        Spacer()
                        
                        Button("Forgot password?") {
                            // Handle forgot password
                        }
                        .buttonStyle(PlainButtonStyle())
                        .foregroundColor(primaryColor)
                        .font(.system(size: 14))
                    }
                }
                
                // Action buttons
                VStack(spacing: 16) {
                    Button(action: {
                        if isRegister {
                            viewModel.register(email: email, password: password)
                        } else {
                            viewModel.login(email: email, password: password)
                        }
                    }) {
                        HStack {
                            if viewModel.isLoading {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle())
                                    .scaleEffect(0.8)
                                    .frame(width: 16, height: 16)
                            }
                            Text(isRegister ? "Create Account" : "Sign In")
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            LinearGradient(
                                colors: [primaryColor, primaryColor.opacity(0.9)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .foregroundColor(.white)
                        .cornerRadius(8)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .disabled(email.isEmpty || password.isEmpty || viewModel.isLoading)
                    
                    HStack {
                        Text(isRegister ? "Already have an account?" : "Don't have an account?")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                        
                        Button(isRegister ? "Sign in" : "Sign up") {
                            withAnimation(.spring(duration: 0.3)) {
                                isRegister.toggle()
                                // Clear form on switch
                                email = ""
                                password = ""
                            }
                        }
                        .buttonStyle(PlainButtonStyle())
                        .foregroundColor(primaryColor)
                        .font(.system(size: 14, weight: .medium))
                    }
                }
                
                // Error message
                if let errorMessage = viewModel.errorMessage {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.red)
                        Text(errorMessage)
                            .foregroundColor(.red)
                            .font(.system(size: 14))
                    }
                    .padding(12)
                    .background(Color.red.opacity(0.1))
                    .cornerRadius(8)
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, 60)
            .frame(maxWidth: 400)
            
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(secondaryBackgroundColor)
    }
}

struct FeatureItem: View {
    let icon: String
    let title: String
    let description: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 24))
                .foregroundColor(.blue)
                .frame(width: 40, height: 40)
                .background(Color.blue.opacity(0.1))
                .cornerRadius(8)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text(description)
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct CheckboxToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                .foregroundColor(configuration.isOn ? .blue : .secondary)
                .onTapGesture {
                    configuration.isOn.toggle()
                }
            
            configuration.label
        }
    }
}

#if DEBUG
struct MacOSLoginView_Previews: PreviewProvider {
    static var previews: some View {
        let config = try! AuthConfig(
            baseURL: URL(string: "https://example.com")!,
            endpoints: .default
        )
        let client = AuthClient(config: config)
        let manager = AuthManager(client: client, storage: KeychainTokenStorage())
        let viewModel = AuthViewModel(authManager: manager)
        
        MacOSLoginView(viewModel: viewModel)
    }
}
#endif
