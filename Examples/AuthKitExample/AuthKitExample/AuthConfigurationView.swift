import SwiftUI
import AuthKit
import AuthKitUI

struct AuthConfigurationView: View {
    @Environment(\.presentationMode) var presentationMode
    @ObservedObject var viewModel: AuthViewModel
    
    @State private var baseURL: String = "https://api.example.com"
    @State private var loginEndpoint: String = ""
    @State private var registerEndpoint: String = ""
    @State private var refreshEndpoint: String = ""
    @State private var logoutEndpoint: String = ""
    @State private var validateEndpoint: String = ""
    @State private var useTestServerEndpoints: Bool = false
    @State private var showingAlert = false
    @State private var alertTitle = ""
    @State private var alertMessage = ""
    @State private var isTestingConnection = false
    @State private var postLoginBehavior: PostLoginBehavior = .defaultDashboard

    @State private var showingModalAuth = false
    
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
    
    private var sectionBackground: Color {
        colorScheme == .dark ? Color(white: 0.12) : Color(white: 0.98)
    }

    var body: some View {
#if os(iOS)
        NavigationView {
            VStack(spacing: 0) {
                contentView
            }
            .navigationTitle("Auth Configuration")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saveConfiguration()
                        presentationMode.wrappedValue.dismiss()
                    }
                    .disabled(baseURL.isEmpty)
                }
            }
        }
#else
        macOSLayout
        .frame(minWidth: 700, idealWidth: 800, maxWidth: .infinity, minHeight: 600, idealHeight: 700, maxHeight: .infinity)
#endif
    }

    var macOSLayout: some View {

        VStack(spacing: 0) {
            macOSHeader

            contentView
        }
    }

    var contentView: some View {
        // Content
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Server Configuration Section
                SectionView(title: "Server Configuration", icon: "server.rack") {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Base URL")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                            TextField("https://api.example.com", text: $baseURL)
                                .textFieldStyle(PlainTextFieldStyle())
                                .padding(12)
                                .background(textFieldBackground)
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(borderColor, lineWidth: 1)
                                )
                                #if os(iOS)
                                .autocapitalization(.none)
                                .keyboardType(.URL)
                                #endif
                            Text("The base URL of your authentication server")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary.opacity(0.7))
                        }
                    }
                }

                // Endpoint Presets Section
                SectionView(title: "Endpoint Presets", icon: "list.bullet.rectangle") {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Toggle(isOn: $useTestServerEndpoints) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Use Test Server Endpoints")
                                        .font(.system(size: 14, weight: .medium))
                                    Text(useTestServerEndpoints ?
                                         "Test server format: /login, /register, /verify, etc." :
                                         "Standard OAuth format: /auth/login, /auth/register, etc.")
                                        .font(.system(size: 12))
                                        .foregroundColor(.secondary)
                                }
                            }
                            .toggleStyle(SwitchToggleStyle())
                            .onChange(of: useTestServerEndpoints) { newValue in
                                if newValue {
                                    loadTestServerEndpoints()
                                } else {
                                    loadDefaultEndpoints()
                                }
                            }
                        }
                    }
                }

                // Custom Endpoints Section
                SectionView(title: "Custom Endpoints", icon: "link") {
                    VStack(alignment: .leading, spacing: 16) {
                        EndpointField(title: "Login", endpoint: $loginEndpoint)
                        EndpointField(title: "Register", endpoint: $registerEndpoint)
                        EndpointField(title: "Refresh", endpoint: $refreshEndpoint)
                        EndpointField(title: "Logout", endpoint: $logoutEndpoint)
                        EndpointField(title: "Validate", endpoint: $validateEndpoint)
                    }
                }

                // Post-Login Behavior Section
                SectionView(title: "Post-Login Behavior", icon: "arrow.right.circle") {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("After successful login")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)
                            Picker("", selection: $postLoginBehavior) {
                                Text("Show Custom Dashboard").tag(PostLoginBehavior.customDashboard)
                                Text("Show Default Dashboard").tag(PostLoginBehavior.defaultDashboard)
                                Text("No Confirmation").tag(PostLoginBehavior.noConfirmation)
                            }
                            .pickerStyle(MenuPickerStyle())
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                            .background(textFieldBackground)
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(borderColor, lineWidth: 1)
                            )

                            HStack {
                                Image(systemName: "info.circle")
                                    .foregroundColor(.blue)
                                    .font(.system(size: 12))
                                Text(getBehaviorDescription())
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                            .padding(8)
                            .background(Color.blue.opacity(0.1))
                            .cornerRadius(6)
                        }
                    }
                }

                // Test Configuration Section
                SectionView(title: "Test Configuration", icon: "checkmark.circle") {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 12) {
                            Button(action: {
                                showingModalAuth = true
                            }) {
                                Label("Show Modal Auth", systemImage: "rectangle.stack")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(SecondaryButtonStyle())

                            Button(action: {
                                testConfiguration()
                            }) {
                                HStack {
                                    if isTestingConnection {
                                        ProgressView()
                                            .progressViewStyle(CircularProgressViewStyle())
                                            .scaleEffect(0.8)
                                            .frame(width: 16, height: 16)
                                    } else {
                                        Image(systemName: "network")
                                    }
                                    Text(isTestingConnection ? "Testing..." : "Test Connection")
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(SecondaryButtonStyle())
                            .disabled(baseURL.isEmpty || isTestingConnection)
                        }

                        Button(action: {
                            resetToDefaults()
                        }) {
                            Label("Reset to Defaults", systemImage: "arrow.counterclockwise")
                                .foregroundColor(.orange)
                        }
                        .buttonStyle(PlainButtonStyle())
                        .padding(.vertical, 8)
                        .padding(.horizontal, 16)
                        .background(Color.orange.opacity(0.1))
                        .cornerRadius(8)
                    }
                }
            }
            .padding(30)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(secondaryBackgroundColor)
        .sheet(isPresented: $showingModalAuth) {
            AuthContentView(
                authManager: viewModel.authManager,
                configuration: AuthUIConfiguration(
                    appTitle: "Modal Auth",
                    primaryColor: .purple,
                    logoSystemName: "person.badge.key",
                    showTokenInfo: false,
                    completionBehavior: .dismissModal,
                    isModal: true
                )
            )
        }
        .onAppear {
            loadCurrentConfiguration()
        }
        .alert(alertTitle, isPresented: $showingAlert) {
            Button("OK") { }
        } message: {
            Text(alertMessage)
        }

    }

    var macOSHeader: some View {
            // Header
            HStack {
                HStack(spacing: 12) {
                    Image(systemName: "gear")
                        .font(.system(size: 24))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.blue, .blue.opacity(0.7)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Text("Auth Configuration")
                        .font(.system(size: 28, weight: .bold))
                }
                Spacer()
                HStack(spacing: 12) {
                    Button("Cancel") {
                        presentationMode.wrappedValue.dismiss()
                    }
                    .buttonStyle(SecondaryButtonStyle())

                    Button("Save") {
                        saveConfiguration()
                        presentationMode.wrappedValue.dismiss()
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(baseURL.isEmpty)
                }
            }
            .padding(.horizontal, 30)
            .padding(.vertical, 20)
            .background(secondaryBackgroundColor)
            .overlay(
                Rectangle()
                    .fill(borderColor)
                    .frame(height: 1),
                alignment: .bottom
            )
    }

    private func loadCurrentConfiguration() {
        let config = AuthConfigurationManager.shared.currentConfig
        baseURL = config.baseURL.absoluteString
        loginEndpoint = config.endpoints.login
        registerEndpoint = config.endpoints.register
        refreshEndpoint = config.endpoints.refresh
        logoutEndpoint = config.endpoints.logout
        validateEndpoint = config.endpoints.validate
        postLoginBehavior = AuthConfigurationManager.shared.postLoginBehavior
        
        // Detect if using test server endpoints
        useTestServerEndpoints = (config.endpoints.login == "/login" &&
                                 config.endpoints.validate == "/verify")
    }
    
    private func loadDefaultEndpoints() {
        let endpoints = AuthEndpoints.default
        loginEndpoint = endpoints.login
        registerEndpoint = endpoints.register
        refreshEndpoint = endpoints.refresh
        logoutEndpoint = endpoints.logout
        validateEndpoint = endpoints.validate
    }
    
    private func loadTestServerEndpoints() {
        let endpoints = TestServerConfiguration.endpoints
        loginEndpoint = endpoints.login
        registerEndpoint = endpoints.register
        refreshEndpoint = endpoints.refresh
        logoutEndpoint = endpoints.logout
        validateEndpoint = endpoints.validate
    }
    
    private func resetToDefaults() {
        baseURL = "https://api.example.com"
        useTestServerEndpoints = false
        loadDefaultEndpoints()
    }
    
    private func testConfiguration() {
        guard let url = URL(string: baseURL) else {
            showAlert(title: "Invalid URL", message: "Please enter a valid base URL")
            return
        }
        
        isTestingConnection = true
        
        // Test basic connectivity to the base URL
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 10.0
        
        let task = URLSession.shared.dataTask(with: request) { data, response, error in
            DispatchQueue.main.async {
                self.isTestingConnection = false
                
                if let error = error {
                    let nsError = error as NSError
                    if nsError.domain == NSURLErrorDomain {
                        switch nsError.code {
                        case NSURLErrorNotConnectedToInternet:
                            self.showAlert(title: "No Internet Connection", 
                                         message: "Please check your network connection and try again.")
                        case NSURLErrorTimedOut:
                            self.showAlert(title: "Connection Timeout", 
                                         message: "The server took too long to respond. Please check the URL and try again.")
                        case NSURLErrorCannotFindHost:
                            self.showAlert(title: "Host Not Found", 
                                         message: "Cannot connect to \(url.host ?? "the server"). Please verify the URL is correct.")
                        case NSURLErrorAppTransportSecurityRequiresSecureConnection:
                            self.showAlert(title: "Security Error", 
                                         message: "App Transport Security requires a secure HTTPS connection. Please use HTTPS instead of HTTP.")
                        default:
                            self.showAlert(title: "Connection Failed", 
                                         message: "Failed to connect: \(error.localizedDescription)")
                        }
                    } else {
                        self.showAlert(title: "Connection Failed", 
                                     message: "Failed to connect: \(error.localizedDescription)")
                    }
                } else if let httpResponse = response as? HTTPURLResponse {
                    let statusCode = httpResponse.statusCode
                    if statusCode >= 200 && statusCode < 300 {
                        self.showAlert(title: "Connection Successful", 
                                     message: "Successfully connected to \(url.host ?? "the server") (HTTP \(statusCode))")
                    } else if statusCode == 404 {
                        self.showAlert(title: "Connection Successful", 
                                     message: "Server is reachable but returned HTTP \(statusCode). This is normal for the base URL - your endpoints may work correctly.")
                    } else if statusCode >= 400 && statusCode < 500 {
                        self.showAlert(title: "Server Reachable", 
                                     message: "Server responded with HTTP \(statusCode). The server is reachable but may require authentication.")
                    } else if statusCode >= 500 {
                        self.showAlert(title: "Server Error", 
                                     message: "Server is reachable but returned an error (HTTP \(statusCode)). The server may be experiencing issues.")
                    } else {
                        self.showAlert(title: "Connection Result", 
                                     message: "Server responded with HTTP \(statusCode)")
                    }
                } else {
                    self.showAlert(title: "Unexpected Response", 
                                 message: "Received an unexpected response from the server.")
                }
            }
        }
        task.resume()
    }
    
    private func showAlert(title: String, message: String) {
        alertTitle = title
        alertMessage = message
        showingAlert = true
    }
    
    private func getBehaviorDescription() -> String {
        switch postLoginBehavior {
        case .customDashboard:
            return "Shows a customized dashboard with profile and protected content"
        case .defaultDashboard:
            return "Shows the built-in AuthKit dashboard"
        case .noConfirmation:
            return "Silently completes login without showing any confirmation view"
        }
    }
    
    private func saveConfiguration() {
        guard let url = URL(string: baseURL) else { return }

        let endpoints = AuthEndpoints(
            login: loginEndpoint,
            register: registerEndpoint,
            refresh: refreshEndpoint,
            logout: logoutEndpoint,
            validate: validateEndpoint
        )

        let responseMapping: ResponseMappingConfiguration?
        if useTestServerEndpoints {
            responseMapping = TestServerConfiguration.responseMapping
        } else {
            responseMapping = nil
        }

        let config = try! AuthConfig(
            baseURL: url,
            endpoints: endpoints,
            responseMapping: responseMapping
        )
        AuthConfigurationManager.shared.updateConfig(config)
        AuthConfigurationManager.shared.updatePostLoginBehavior(postLoginBehavior)
    }
}

struct EndpointField: View {
    let title: String
    @Binding var endpoint: String
    @Environment(\.colorScheme) var colorScheme
    
    private var textFieldBackground: Color {
        colorScheme == .dark ? Color(white: 0.2) : Color(white: 0.97)
    }
    
    private var borderColor: Color {
        colorScheme == .dark ? Color(white: 0.3) : Color(white: 0.85)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.secondary)
            TextField("/auth/\(title.lowercased())", text: $endpoint)
                #if os(iOS)
                .autocapitalization(.none)
                #else
                .textFieldStyle(PlainTextFieldStyle())
                .padding(12)
                .background(textFieldBackground)
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(borderColor, lineWidth: 1)
                )
                #endif
        }
    }
}

struct SectionView<Content: View>: View {
    let title: String
    let icon: String
    let content: Content
    @Environment(\.colorScheme) var colorScheme
    
    private var sectionBackground: Color {
        colorScheme == .dark ? Color(white: 0.12) : Color(white: 0.98)
    }
    
    private var borderColor: Color {
        colorScheme == .dark ? Color(white: 0.3) : Color(white: 0.85)
    }
    
    init(title: String, icon: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.content = content()
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundColor(.blue)
                    .frame(width: 28, height: 28)
                    .background(Color.blue.opacity(0.1))
                    .cornerRadius(6)
                
                Text(title)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.primary)
                
                Spacer()
            }
            
            content
                .padding(20)
                .background(sectionBackground)
                .cornerRadius(10)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(borderColor, lineWidth: 1)
                )
        }
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) var isEnabled
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(
                LinearGradient(
                    colors: isEnabled ? [.blue, .blue.opacity(0.9)] : [Color.gray.opacity(0.3), Color.gray.opacity(0.3)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .foregroundColor(.white)
            .cornerRadius(8)
            .opacity(configuration.isPressed ? 0.9 : 1.0)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.isEnabled) var isEnabled
    
    private var borderColor: Color {
        colorScheme == .dark ? Color(white: 0.3) : Color(white: 0.85)
    }
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color.clear)
            .foregroundColor(isEnabled ? .primary : .secondary)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(borderColor, lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.7 : 1.0)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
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
    
    AuthConfigurationView(viewModel: viewModel)
}
