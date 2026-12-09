import AuthKit
import SwiftUI

@available(iOS 15.0, macOS 12.0, *)
public struct EmailVerificationView: View {
    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.dismiss) var dismiss

    @State private var verificationToken = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var successMessage: String?
    @FocusState private var isTokenFocused: Bool

    public let email: String
    public let onVerified: (() -> Void)?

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

    public init(email: String, onVerified: (() -> Void)? = nil) {
        self.email = email
        self.onVerified = onVerified
    }

    public var body: some View {
        VStack(spacing: 24) {
            // Header
            VStack(spacing: 8) {
                Image(systemName: "envelope.badge")
                    .font(.system(size: 60))
                    .foregroundColor(.accentColor)

                Text("Verify Your Email")
                    .font(.title)
                    .fontWeight(.bold)

                Text("We've sent a verification code to:")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                Text(email)
                    .font(.subheadline)
                    .fontWeight(.medium)
            }
            .padding(.top, 40)

            Spacer()

            // Verification token input
            VStack(alignment: .leading, spacing: 8) {
                Text("Verification Code")
                    .font(.caption)
                    .foregroundColor(.secondary)

                TextField("Enter verification code", text: $verificationToken)
                    .textFieldStyle(.plain)
                    .focused($isTokenFocused)
                    .padding()
                    .background(textFieldBackground)
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(borderColor, lineWidth: 1)
                    )
                    .textContentType(.oneTimeCode)
                    #if os(iOS)
                    .keyboardType(.numberPad)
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

            // Verify button
            Button(action: verifyEmail) {
                HStack {
                    if isLoading {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            .scaleEffect(0.8)
                    }
                    Text(isLoading ? "Verifying..." : "Verify Email")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(verificationToken.isEmpty ? Color.gray.opacity(0.3) : Color.accentColor)
                .foregroundColor(.white)
                .cornerRadius(8)
            }
            .disabled(verificationToken.isEmpty || isLoading)

            // Resend verification button
            Button(action: resendVerification) {
                Text("Didn't receive the code? Resend")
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
            isTokenFocused = true
        }
    }

    private func verifyEmail() {
        errorMessage = nil
        successMessage = nil
        isLoading = true

        Task {
            do {
                try await authManager.verifyEmail(token: verificationToken)
                await MainActor.run {
                    isLoading = false
                    successMessage = "Email verified successfully!"
                    onVerified?()

                    // Dismiss after a short delay
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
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

    private func resendVerification() {
        errorMessage = nil
        successMessage = nil
        isLoading = true

        Task {
            do {
                try await authManager.resendVerificationEmail(email: email)
                await MainActor.run {
                    isLoading = false
                    successMessage = "Verification code sent!"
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
struct EmailVerificationView_Previews: PreviewProvider {
    static var previews: some View {
        EmailVerificationView(email: "user@example.com")
            .environmentObject(
                AuthManager(
                    client: try! AuthClient(baseURL: URL(string: "https://api.example.com")!)
                )
            )
    }
}
#endif
