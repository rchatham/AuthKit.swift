import SwiftUI
import AuthKit

@available(iOS 15.0, macOS 12.0, *)
public struct AuthRequired<Content: View, FallbackContent: View>: View {
    @ObservedObject private var viewModel: AuthViewModel
    private let content: () -> Content
    private let fallback: () -> FallbackContent
    private let requiresAuth: Bool
    
    public init(
        viewModel: AuthViewModel,
        requiresAuth: Bool = true,
        @ViewBuilder content: @escaping () -> Content,
        @ViewBuilder fallback: @escaping () -> FallbackContent
    ) {
        self.viewModel = viewModel
        self.requiresAuth = requiresAuth
        self.content = content
        self.fallback = fallback
    }
    
    public var body: some View {
        Group {
            if isAuthenticated {
                content()
            } else {
                fallback()
            }
        }
    }
    
    private var isAuthenticated: Bool {
        if !requiresAuth { return true }
        
        switch viewModel.authState {
        case .authenticated:
            return true
        case .unauthenticated, .loading:
            return false
        }
    }
}

@available(iOS 15.0, macOS 12.0, *)
public extension AuthRequired where FallbackContent == AuthRequiredFallbackView {
    init(
        viewModel: AuthViewModel,
        requiresAuth: Bool = true,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(
            viewModel: viewModel,
            requiresAuth: requiresAuth,
            content: content,
            fallback: { AuthRequiredFallbackView() }
        )
    }
}

@available(iOS 15.0, macOS 12.0, *)
public struct AuthRequiredFallbackView: View {
    public init() {}
    
    public var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.shield")
                .font(.system(size: 50))
                .foregroundColor(.secondary)
            
            Text("Authentication Required")
                .font(.title2)
                .fontWeight(.semibold)
            
            Text("You need to be logged in to view this content.")
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .background(Color.gray.opacity(0.1))
        .cornerRadius(12)
        .padding(.horizontal)
    }
}

@available(iOS 15.0, macOS 12.0, *)
public extension View {
    func authRequired(
        _ viewModel: AuthViewModel,
        requiresAuth: Bool = true
    ) -> some View {
        AuthRequired(
            viewModel: viewModel,
            requiresAuth: requiresAuth,
            content: { self },
            fallback: { AuthRequiredFallbackView() }
        )
    }
    
    func authRequired<FallbackContent: View>(
        _ viewModel: AuthViewModel,
        requiresAuth: Bool = true,
        @ViewBuilder fallback: @escaping () -> FallbackContent
    ) -> some View {
        AuthRequired(
            viewModel: viewModel,
            requiresAuth: requiresAuth,
            content: { self },
            fallback: fallback
        )
    }
}