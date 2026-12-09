import AuthKit
import SwiftUI

@available(iOS 15.0, macOS 12.0, *)
public struct ForgotPasswordView: View {
    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.dismiss) var dismiss

    @State private var email = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var successMessage: String?
    @FocusState private var isEmailFocused: Bool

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

    public init() {}

    public var body: some View {
        VStack(spacing: 24) {
            // Header
            VStack(spacing: 8) {
                Image(systemName: "lock.rotation")
                    .font(.system(size: 60))
                    .foregroundColor(.accentColor)

                Text("Reset Password")
                    .font(.title)
                    .fontWeight(.bold)

                Text("Enter your email address and we'll send you a link to reset your password.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.top, 40)

            Spacer()

            // Email input
            VStack(alignment: .leading, spacing: 8) {
                Text("Email")
                    .font(.caption)
                    .foregroundColor(.secondary)

                TextField("Enter your email", text: $email)
                    .textFieldStyle(.plain)
                    .focused($isEmailFocused)
                    .padding()
                    .background(textFieldBackground)
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(borderColor, lineWidth: 1)
                    )
                    #if os(iOS)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    #else
                    .disableAutocorrection(true)
                    #endif
            }

            // Error message
            if let errorMessage = errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundColor(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            // Success message
            if let successMessage = successMessage {
                Text(successMessage)
                    .font(.caption)
                    .foregroundColor(.green)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            // Submit button
            Button(action: sendResetEmail) {
                HStack {
                    if isLoading {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            .scaleEffect(0.8)
                    }
                    Text(isLoading ? "Sending..." : "Send Reset Link")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(email.isEmpty ? Color.gray.opacity(0.3) : Color.accentColor)
                .foregroundColor(.white)
                .cornerRadius(8)
            }
            .disabled(email.isEmpty || isLoading)

            // Back button
            Button(action: { dismiss() }) {
                Text("Back to Login")
                    .font(.subheadline)
                    .foregroundColor(.accentColor)
            }
            .disabled(isLoading)

            Spacer()
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: 500)
        .background(backgroundColor)
        .onAppear {
            isEmailFocused = true
        }
    }

    private func sendResetEmail() {
        errorMessage = nil
        successMessage = nil
        isLoading = true

        Task {
            do {
                try await authManager.forgotPassword(email: email)
                await MainActor.run {
                    isLoading = false
                    successMessage = "Password reset link sent to your email!"

                    // Dismiss after delay
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        dismiss()
                    }
                }
            } catch {
                await MainActor.run {
                    isLoading = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}

#if DEBUG
@available(iOS 15.0, macOS 12.0, *)
struct ForgotPasswordView_Previews: PreviewProvider {
    static var previews: some View {
        ForgotPasswordView()
            .environmentObject(
                AuthManager(
                    client: try! AuthClient(baseURL: URL(string: "https://api.example.com")!)
                )
            )
    }
}
#endif
