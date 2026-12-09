import AuthKit
import SwiftUI

@available(iOS 15.0, macOS 12.0, *)
public struct ChangePasswordView: View {
    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.dismiss) var dismiss

    @State private var currentPassword = ""
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var showPasswords = false
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var successMessage: String?
    @FocusState private var focusedField: Field?

    enum Field: Hashable {
        case currentPassword
        case newPassword
        case confirmPassword
    }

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

    private var passwordsMatch: Bool {
        !confirmPassword.isEmpty && newPassword == confirmPassword
    }

    private var passwordValidation: String? {
        if newPassword.count < policy.minimumPasswordLength && !newPassword.isEmpty {
            return "New password must be at least \(policy.minimumPasswordLength) characters"
        }
        if !confirmPassword.isEmpty && newPassword != confirmPassword {
            return "Passwords do not match"
        }
        if !newPassword.isEmpty && newPassword == currentPassword {
            return "New password must be different from current password"
        }
        return nil
    }

    /// The rules the new password must meet.
    public let policy: CredentialPolicy

    public init(policy: CredentialPolicy = .vaporServer) {
        self.policy = policy
    }

    public var body: some View {
        VStack(spacing: 24) {
            // Header
            VStack(spacing: 8) {
                Image(systemName: "lock.shield")
                    .font(.system(size: 60))
                    .foregroundColor(.accentColor)

                Text("Change Password")
                    .font(.title)
                    .fontWeight(.bold)

                Text("Update your account password")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            .padding(.top, 40)

            Spacer()

            // Current password field
            VStack(alignment: .leading, spacing: 8) {
                Text("Current Password")
                    .font(.caption)
                    .foregroundColor(.secondary)

                HStack {
                    if showPasswords {
                        TextField("Enter current password", text: $currentPassword)
                            .textFieldStyle(.plain)
                            .focused($focusedField, equals: .currentPassword)
                    } else {
                        SecureField("Enter current password", text: $currentPassword)
                            .textFieldStyle(.plain)
                            .focused($focusedField, equals: .currentPassword)
                    }

                    Button(action: { showPasswords.toggle() }) {
                        Image(systemName: showPasswords ? "eye.slash.fill" : "eye.fill")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                .padding()
                .background(textFieldBackground)
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(borderColor, lineWidth: 1)
                )
                #if os(iOS)
                .textContentType(.password)
                #endif
            }

            // New password field
            VStack(alignment: .leading, spacing: 8) {
                Text("New Password")
                    .font(.caption)
                    .foregroundColor(.secondary)

                HStack {
                    if showPasswords {
                        TextField("Enter new password", text: $newPassword)
                            .textFieldStyle(.plain)
                            .focused($focusedField, equals: .newPassword)
                    } else {
                        SecureField("Enter new password", text: $newPassword)
                            .textFieldStyle(.plain)
                            .focused($focusedField, equals: .newPassword)
                    }
                }
                .padding()
                .background(textFieldBackground)
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(borderColor, lineWidth: 1)
                )
                #if os(iOS)
                .textContentType(.newPassword)
                #endif
            }

            // Confirm password field
            VStack(alignment: .leading, spacing: 8) {
                Text("Confirm New Password")
                    .font(.caption)
                    .foregroundColor(.secondary)

                HStack {
                    if showPasswords {
                        TextField("Confirm new password", text: $confirmPassword)
                            .textFieldStyle(.plain)
                            .focused($focusedField, equals: .confirmPassword)
                    } else {
                        SecureField("Confirm new password", text: $confirmPassword)
                            .textFieldStyle(.plain)
                            .focused($focusedField, equals: .confirmPassword)
                    }

                    if passwordsMatch {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                    }
                }
                .padding()
                .background(textFieldBackground)
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(borderColor, lineWidth: 1)
                )
                #if os(iOS)
                .textContentType(.newPassword)
                #endif
            }

            // Validation message
            if let validation = passwordValidation {
                Text(validation)
                    .font(.caption)
                    .foregroundColor(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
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

            // Change password button
            Button(action: changePassword) {
                HStack {
                    if isLoading {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            .scaleEffect(0.8)
                    }
                    Text(isLoading ? "Changing..." : "Change Password")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(canSubmit ? Color.accentColor : Color.gray.opacity(0.3))
                .foregroundColor(.white)
                .cornerRadius(8)
            }
            .disabled(!canSubmit || isLoading)

            // Cancel button
            Button(action: { dismiss() }) {
                Text("Cancel")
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
            focusedField = .currentPassword
        }
    }

    private var canSubmit: Bool {
        !currentPassword.isEmpty && newPassword.count >= policy.minimumPasswordLength && passwordsMatch && newPassword != currentPassword
    }

    private func changePassword() {
        errorMessage = nil
        successMessage = nil
        isLoading = true

        Task {
            do {
                try await authManager.changePassword(
                    currentPassword: currentPassword,
                    newPassword: newPassword
                )
                await MainActor.run {
                    isLoading = false
                    successMessage = "Password changed successfully!"

                    // Clear fields
                    currentPassword = ""
                    newPassword = ""
                    confirmPassword = ""

                    // Dismiss after delay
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
}

#if DEBUG
@available(iOS 15.0, macOS 12.0, *)
struct ChangePasswordView_Previews: PreviewProvider {
    static var previews: some View {
        ChangePasswordView()
            .environmentObject(
                AuthManager(
                    client: try! AuthClient(baseURL: URL(string: "https://api.example.com")!)
                )
            )
    }
}
#endif
