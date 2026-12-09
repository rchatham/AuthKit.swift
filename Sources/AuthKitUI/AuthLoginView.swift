import AuthKit
import SwiftUI

@available(iOS 15.0, macOS 12.0, *)
public struct AuthLoginView: View {
    @ObservedObject var viewModel: AuthViewModel
    @State private var email = ""
    @State private var password = ""
    @State private var isRegister = false
    @State private var showPassword = false
    @FocusState private var focusedField: Field?
    @State private var isHoveringLoginButton = false
    @State private var isHoveringToggleButton = false

    enum Field: Hashable {
        case email
        case password
    }

    private let configuration: AuthUIConfiguration

    @Environment(\.colorScheme) var colorScheme
    @Environment(\.presentationMode) var presentationMode

    private var backgroundColor: Color {
        #if os(macOS)
            colorScheme == .dark ? Color(white: 0.12) : Color.white
        #else
            Color(UIColor.systemBackground)
        #endif
    }

    private var textFieldBackground: Color {
        #if os(macOS)
            colorScheme == .dark ? Color(white: 0.18) : Color(white: 0.96)
        #else
            Color(UIColor.secondarySystemBackground)
        #endif
    }

    private var borderColor: Color {
        #if os(macOS)
            colorScheme == .dark ? Color(white: 0.25) : Color(white: 0.9)
        #else
            Color(UIColor.separator)
        #endif
    }

    public init(viewModel: AuthViewModel, configuration: AuthUIConfiguration = .default) {
        self.viewModel = viewModel
        self.configuration = configuration
    }

    public var body: some View {
        #if os(macOS)
            contentView
                .frame(width: 500, height: 600)
                .background(Color.clear)
                .onAppear {
                    isRegister = configuration.startsWithRegister
                    focusedField = .email
                }
        #else
            NavigationView {
                contentView
                    .frame(maxWidth: 500)
                    .navigationBarHidden(true)
            }
            .onAppear {
                isRegister = configuration.startsWithRegister
                focusedField = .email
            }
        #endif
    }

    private var contentView: some View {
        ZStack {
            VStack(spacing: 0) {
                Spacer()

                VStack(spacing: 32) {
                    // Logo and title
                    VStack(spacing: 20) {
                        ZStack {
                            Circle()
                                .fill(configuration.primaryColor.opacity(0.1))
                                .frame(width: 100, height: 100)
                                .blur(radius: 10)

                            Image(systemName: configuration.logoSystemName)
                                .font(.system(size: 50))
                                .foregroundStyle(
                                    LinearGradient(
                                        colors: [
                                            configuration.primaryColor,
                                            configuration.primaryColor.opacity(0.8),
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .shadow(
                                    color: configuration.primaryColor.opacity(0.3), radius: 10,
                                    x: 0, y: 5)
                        }
                        .scaleEffect(isRegister ? 0.95 : 1.0)
                        .animation(.spring(response: 0.5, dampingFraction: 0.7), value: isRegister)

                        VStack(spacing: 8) {
                            Text(configuration.appTitle)
                                .font(.system(size: 34, weight: .bold, design: .rounded))
                                .foregroundColor(.primary)

                            Text(isRegister ? "Create your account" : "Welcome back")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.secondary)
                                .animation(
                                    .spring(response: 0.4, dampingFraction: 0.8), value: isRegister)
                        }
                    }

                    // Form fields
                    VStack(spacing: 20) {
                        emailField
                        passwordField
                    }

                    // Action buttons
                    VStack(spacing: 16) {
                        loginButton
                        toggleButton
                    }

                    // Error message
                    if let errorMessage = viewModel.errorMessage {
                        errorView(message: errorMessage)
                    }
                }
                .padding(.horizontal, 40)
                #if os(macOS)
                    .padding(.vertical, 40)
                #endif

                Spacer()
            }
            #if os(iOS)
                .padding()
            #endif

            // Dismiss button for macOS modal
            #if os(macOS)
                if configuration.isModal {
                    VStack {
                        HStack {
                            Spacer()
                            Button(action: {
                                presentationMode.wrappedValue.dismiss()
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 24))
                                    .foregroundColor(.secondary.opacity(0.6))
                                    .background(Circle().fill(Color.black.opacity(0.001)))
                            }
                            .buttonStyle(PlainButtonStyle())
                            .help("Close")
                            .padding(20)
                        }
                        Spacer()
                    }
                }
            #endif
        }
    }

    private var emailField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Email", systemImage: "envelope")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.secondary)

            TextField("you@example.com", text: $email)
                #if os(macOS)
                    .textFieldStyle(PlainTextFieldStyle())
                    .font(.system(size: 15))
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(textFieldBackground)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(
                                        focusedField == .email
                                            ? configuration.primaryColor : borderColor,
                                        lineWidth: focusedField == .email ? 2 : 1)
                            )
                    )
                #else
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .autocapitalization(.none)
                #endif
                .focused($focusedField, equals: .email)
                .onSubmit {
                    focusedField = .password
                }
        }
    }

    private var passwordField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Password", systemImage: "lock")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.secondary)

            HStack {
                Group {
                    if showPassword {
                        TextField("Enter your password", text: $password)
                    } else {
                        SecureField("Enter your password", text: $password)
                    }
                }
                #if os(macOS)
                    .textFieldStyle(PlainTextFieldStyle())
                    .font(.system(size: 15))
                #else
                    .textContentType(.password)
                #endif

                Button(action: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showPassword.toggle()
                    }
                }) {
                    Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill")
                        .font(.system(size: 16))
                        .foregroundColor(showPassword ? configuration.primaryColor : .secondary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(PlainButtonStyle())
                #if os(macOS)
                    .help(showPassword ? "Hide password" : "Show password")
                #endif
            }
            #if os(macOS)
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(textFieldBackground)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(
                                    focusedField == .password
                                        ? configuration.primaryColor : borderColor,
                                    lineWidth: focusedField == .password ? 2 : 1)
                        )
                )
            #else
                .textFieldStyle(RoundedBorderTextFieldStyle())
            #endif
            .focused($focusedField, equals: .password)
            .onSubmit {
                if canSubmit {
                    performAction()
                }
            }
        }
    }

    private var loginButton: some View {
        Button(action: performAction) {
            HStack(spacing: 10) {
                if viewModel.isLoading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .scaleEffect(0.8)
                        .frame(width: 16, height: 16)
                }
                Text(isRegister ? "Create Account" : "Sign In")
                    .font(.system(size: 16, weight: .semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                LinearGradient(
                    colors: [configuration.primaryColor, configuration.primaryColor.opacity(0.9)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .foregroundColor(.white)
            .cornerRadius(10)
            #if os(macOS)
                .scaleEffect(isHoveringLoginButton ? 1.02 : 1.0)
                .onHover { hovering in
                    if canSubmit && !viewModel.isLoading {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isHoveringLoginButton = hovering
                        }
                    }
                }
            #endif
        }
        .buttonStyle(PlainButtonStyle())
        .disabled(!canSubmit || viewModel.isLoading)
        .opacity(canSubmit ? 1.0 : 0.6)
    }

    private var toggleButton: some View {
        Button(action: {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                isRegister.toggle()
                email = ""
                password = ""
                focusedField = .email
            }
        }) {
            HStack(spacing: 4) {
                Text(isRegister ? "Already have an account?" : "Don't have an account?")
                    .font(.system(size: 15))
                    .foregroundColor(.secondary)

                Text(isRegister ? "Sign in" : "Sign up")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(configuration.primaryColor)
                    .underline()
            }
            #if os(macOS)
                .scaleEffect(isHoveringToggleButton ? 1.05 : 1.0)
                .onHover { hovering in
                    withAnimation(.easeInOut(duration: 0.15)) {
                        isHoveringToggleButton = hovering
                    }
                }
            #endif
        }
        .buttonStyle(PlainButtonStyle())
    }

    private func errorView(message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 16))
                .foregroundColor(.red)

            Text(message)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.red)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.red.opacity(0.1))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.red.opacity(0.3), lineWidth: 1)
                )
        )
        .transition(
            .asymmetric(
                insertion: .move(edge: .top).combined(with: .opacity),
                removal: .scale.combined(with: .opacity)
            ))
    }

    /// Whether the form meets the rules for the current mode.
    ///
    /// The form has no name field, and the view model registers the email as the
    /// username, so registration is checked without the name requirement.
    private var canSubmit: Bool {
        guard isRegister else {
            return SignInValidation.canSubmit(email: email, password: password)
        }
        var policy = configuration.credentialPolicy
        policy.requiresName = false
        return RegistrationValidation.validate(name: "", email: email, password: password, policy: policy).isValid
    }

    private func performAction() {
        guard canSubmit else { return }
        if isRegister {
            viewModel.register(email: email, password: password)
        } else {
            viewModel.login(email: email, password: password)
        }
    }
}

