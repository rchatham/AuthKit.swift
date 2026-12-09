import SwiftUI
import AuthKit
import AuthKitUI

struct ProtectedContentView: View {
    @ObservedObject var viewModel: AuthViewModel
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.dismiss) var dismiss
    
    // Example data that would be protected
    private let userEmail = "user@example.com"
    private let userName = "John Doe"
    private let userID = 1234567890
    private let userDocuments = ["Document 1", "Document 2", "Secret File"]
    
    private var backgroundColor: Color {
        colorScheme == .dark ? Color(white: 0.1) : Color(white: 0.95)
    }
    
    var body: some View {
        #if os(macOS)
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Protected Content")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                
                Spacer()
                
                Button(action: {
                    dismiss()
                }) {
                    Label("Close", systemImage: "xmark.circle.fill")
                }
                .buttonStyle(.bordered)
            }
            .padding()
            .background(Color(NSColor.windowBackgroundColor))
            
            Divider()
            
            ScrollView {
                VStack(spacing: 20) {
                    BasicProtectedInfoView(
                        userEmail: userEmail,
                        userName: userName,
                        userID: userID,
                        documentCount: userDocuments.count,
                        viewModel: viewModel
                    )
                    
                    ProtectedViewsSection(viewModel: viewModel)
                    
                    DocumentListSection(
                        documents: userDocuments,
                        viewModel: viewModel
                    )
                }
                .padding()
            }
            .background(backgroundColor)
        }
        .frame(minWidth: 700, minHeight: 600)
        #else
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    BasicProtectedInfoView(
                        userEmail: userEmail,
                        userName: userName,
                        userID: userID,
                        documentCount: userDocuments.count,
                        viewModel: viewModel
                    )
                    
                    ProtectedViewsSection(viewModel: viewModel)
                    
                    DocumentListSection(
                        documents: userDocuments,
                        viewModel: viewModel
                    )
                }
                .padding()
            }
            .navigationTitle("Protected Content")
        }
        #endif
    }
}

// MARK: - Sub Views

struct BasicProtectedInfoView: View {
    let userEmail: String
    let userName: String
    let userID: Int
    let documentCount: Int
    @ObservedObject var viewModel: AuthViewModel
    @Environment(\.colorScheme) var colorScheme
    
    private var sectionBackground: Color {
        colorScheme == .dark ? Color(white: 0.15) : Color.white
    }
    
    private var borderColor: Color {
        colorScheme == .dark ? Color(white: 0.3) : Color(white: 0.85)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "person.text.rectangle")
                    .font(.title2)
                    .foregroundColor(.blue)
                Text("Basic Protected Information")
                    .font(.headline)
            }
            
            VStack(alignment: .leading, spacing: 8) {
                UserInfoRow(label: "Email:", value: userEmail, icon: "envelope.fill", color: .blue, viewModel: viewModel)
                UserInfoRow(label: "Name:", value: userName, icon: "person.fill", color: .primary, viewModel: viewModel)
                UserInfoRow(label: "User ID:", value: "\(userID)", icon: "number.circle.fill", color: .secondary, viewModel: viewModel)
                UserInfoRow(label: "Documents:", value: "\(documentCount) items", icon: "doc.fill", color: .secondary, viewModel: viewModel)
            }
        }
        .padding()
        .background(sectionBackground)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(borderColor, lineWidth: 1)
        )
        #if os(macOS)
        .shadow(color: Color.black.opacity(0.05), radius: 2, x: 0, y: 1)
        #endif
    }
}

struct UserInfoRow: View {
    let label: String
    let value: String
    var icon: String = ""
    let color: Color
    @ObservedObject var viewModel: AuthViewModel
    
    var body: some View {
        HStack(spacing: 12) {
            if !icon.isEmpty {
                Image(systemName: icon)
                    .foregroundColor(color.opacity(0.7))
                    .frame(width: 20)
            }
            
            Text(label)
                .fontWeight(.medium)
                .frame(width: 80, alignment: .leading)
            
            AuthProtectedText(value, viewModel: viewModel)
                .foregroundColor(color)
            
            Spacer()
        }
    }
}

struct ProtectedViewsSection: View {
    @ObservedObject var viewModel: AuthViewModel
    @Environment(\.colorScheme) var colorScheme
    
    private var sectionBackground: Color {
        colorScheme == .dark ? Color(white: 0.15) : Color.white
    }
    
    private var borderColor: Color {
        colorScheme == .dark ? Color(white: 0.3) : Color(white: 0.85)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "lock.rectangle.stack")
                    .font(.title2)
                    .foregroundColor(.blue)
                Text("Protected Views")
                    .font(.headline)
            }
            
            VStack(spacing: 12) {
                AdminPanelView(viewModel: viewModel)
                Divider()
                FinancialInfoView(viewModel: viewModel)
                Divider()
                PublicInfoView(viewModel: viewModel)
            }
        }
        .padding()
        .background(sectionBackground)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(borderColor, lineWidth: 1)
        )
        #if os(macOS)
        .shadow(color: Color.black.opacity(0.05), radius: 2, x: 0, y: 1)
        #endif
    }
}

struct AdminPanelView: View {
    @ObservedObject var viewModel: AuthViewModel
    
    var body: some View {
        VStack {
            Text("Admin Panel")
                .font(.title3)
                .fontWeight(.semibold)
            
            Button(action: {
                // Dangerous action
            }) {
                Label("Delete All Data", systemImage: "trash.fill")
                    #if os(macOS)
                    .frame(maxWidth: .infinity)
                    #endif
            }
            #if os(macOS)
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(.red)
            #else
            .foregroundColor(.white)
            .padding()
            .frame(maxWidth: .infinity)
            .background(Color.red)
            .cornerRadius(8)
            #endif
        }
        .authRequired(viewModel)
    }
}

struct FinancialInfoView: View {
    @ObservedObject var viewModel: AuthViewModel
    
    var body: some View {
        VStack {
            Text("Financial Information")
                .font(.title3)
                .fontWeight(.semibold)
            
            HStack {
                Text("Balance:")
                Text("$10,000.00")
                    .fontWeight(.bold)
                    .foregroundColor(.green)
            }
            
            HStack {
                Text("Account:")
                Text("**** **** **** 1234")
                    .font(.system(.body, design: .monospaced))
            }
        }
        .authRequired(viewModel) {
            FinancialInfoFallback()
        }
    }
}

struct FinancialInfoFallback: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "creditcard.fill")
                .font(.system(size: 40))
                .foregroundColor(.orange)
            
            Text("Financial Data Protected")
                .font(.headline)
            
            Text("Please log in to view your financial information.")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .background(Color.orange.opacity(0.1))
        .cornerRadius(8)
    }
}

struct PublicInfoView: View {
    @ObservedObject var viewModel: AuthViewModel
    
    var body: some View {
        VStack {
            Text("Public Information")
                .font(.title3)
                .fontWeight(.semibold)
            
            Text("This content is always visible to everyone.")
                .foregroundColor(.secondary)
        }
        .authRequired(viewModel, requiresAuth: false)
    }
}

struct DocumentListSection: View {
    let documents: [String]
    @ObservedObject var viewModel: AuthViewModel
    @Environment(\.colorScheme) var colorScheme
    
    private var sectionBackground: Color {
        colorScheme == .dark ? Color(white: 0.15) : Color.white
    }
    
    private var borderColor: Color {
        colorScheme == .dark ? Color(white: 0.3) : Color(white: 0.85)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "folder.fill")
                    .font(.title2)
                    .foregroundColor(.green)
                Text("Document List")
                    .font(.headline)
            }
            
            LazyVStack(spacing: 8) {
                ForEach(documents.indices, id: \.self) { index in
                    DocumentRow(document: documents[index], viewModel: viewModel)
                }
            }
        }
        .authRequired(viewModel) {
            DocumentListFallback()
        }
        .padding()
        .background(sectionBackground)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(borderColor, lineWidth: 1)
        )
        #if os(macOS)
        .shadow(color: Color.black.opacity(0.05), radius: 2, x: 0, y: 1)
        #endif
    }
}

struct DocumentRow: View {
    let document: String
    @ObservedObject var viewModel: AuthViewModel
    @Environment(\.colorScheme) var colorScheme
    
    private var rowBackground: Color {
        colorScheme == .dark ? Color(white: 0.2) : Color(white: 0.98)
    }
    
    var body: some View {
        HStack {
            Image(systemName: "doc.fill")
                .foregroundColor(.blue)
                .frame(width: 24)
            
            AuthProtectedText(document, viewModel: viewModel)
                .font(.system(size: 14))
            
            Spacer()
            
            Button(action: {
                // View document
            }) {
                Label("View", systemImage: "eye")
                    .labelStyle(.titleOnly)
            }
            #if os(macOS)
            .buttonStyle(.bordered)
            .controlSize(.small)
            #else
            .font(.caption)
            .foregroundColor(.blue)
            #endif
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(rowBackground)
        .cornerRadius(6)
    }
}

struct DocumentListFallback: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "folder.badge.questionmark")
                .font(.system(size: 30))
                .foregroundColor(.gray)
            
            Text("No documents available")
                .font(.subheadline)
                .foregroundColor(.secondary)
            
            Text("Log in to access your documents")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding()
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
    
    ProtectedContentView(viewModel: viewModel)
}
