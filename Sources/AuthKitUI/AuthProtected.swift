import SwiftUI
import AuthKit

@propertyWrapper
public struct AuthProtected<Value> {
    public let wrappedValue: Value
    private let fallbackValue: Value
    private let viewModel: AuthViewModel
    private let requiresAuth: Bool
    
    public init(
        wrappedValue: Value,
        fallback: Value,
        viewModel: AuthViewModel,
        requiresAuth: Bool = true
    ) {
        self.wrappedValue = wrappedValue
        self.fallbackValue = fallback
        self.viewModel = viewModel
        self.requiresAuth = requiresAuth
    }
    
    @MainActor
    public var projectedValue: Value {
        if !requiresAuth { return wrappedValue }
        
        switch viewModel.authState {
        case .authenticated:
            return wrappedValue
        case .unauthenticated, .loading:
            return fallbackValue
        }
    }
}

public extension AuthProtected where Value: ExpressibleByStringLiteral {
    init(
        wrappedValue: Value,
        viewModel: AuthViewModel,
        requiresAuth: Bool = true
    ) {
        self.init(
            wrappedValue: wrappedValue,
            fallback: "[Protected]" as! Value,
            viewModel: viewModel,
            requiresAuth: requiresAuth
        )
    }
}

public extension AuthProtected where Value: ExpressibleByIntegerLiteral {
    init(
        wrappedValue: Value,
        viewModel: AuthViewModel,
        requiresAuth: Bool = true
    ) {
        self.init(
            wrappedValue: wrappedValue,
            fallback: 0 as! Value,
            viewModel: viewModel,
            requiresAuth: requiresAuth
        )
    }
}

public extension AuthProtected where Value: ExpressibleByFloatLiteral {
    init(
        wrappedValue: Value,
        viewModel: AuthViewModel,
        requiresAuth: Bool = true
    ) {
        self.init(
            wrappedValue: wrappedValue,
            fallback: 0.0 as! Value,
            viewModel: viewModel,
            requiresAuth: requiresAuth
        )
    }
}

public extension AuthProtected where Value: ExpressibleByBooleanLiteral {
    init(
        wrappedValue: Value,
        viewModel: AuthViewModel,
        requiresAuth: Bool = true
    ) {
        self.init(
            wrappedValue: wrappedValue,
            fallback: false as! Value,
            viewModel: viewModel,
            requiresAuth: requiresAuth
        )
    }
}

public extension AuthProtected where Value: ExpressibleByArrayLiteral {
    init(
        wrappedValue: Value,
        viewModel: AuthViewModel,
        requiresAuth: Bool = true
    ) {
        self.init(
            wrappedValue: wrappedValue,
            fallback: [] as! Value,
            viewModel: viewModel,
            requiresAuth: requiresAuth
        )
    }
}

public extension AuthProtected where Value: ExpressibleByNilLiteral {
    init(
        wrappedValue: Value,
        viewModel: AuthViewModel,
        requiresAuth: Bool = true
    ) {
        self.init(
            wrappedValue: wrappedValue,
            fallback: nil,
            viewModel: viewModel,
            requiresAuth: requiresAuth
        )
    }
}

@available(iOS 15.0, macOS 12.0, *)
public struct AuthProtectedText: View {
    private let text: String
    @State private var isProtected: Bool
    private let maskCharacter: String
    @ObservedObject private var viewModel: AuthViewModel
    private let requiresAuth: Bool
    
    public init(
        _ text: String,
        viewModel: AuthViewModel,
        requiresAuth: Bool = true,
        maskCharacter: String = "•"
    ) {
        self.text = text
        self.maskCharacter = maskCharacter
        self.viewModel = viewModel
        self.requiresAuth = requiresAuth
        self._isProtected = State(initialValue: requiresAuth)
    }
    
    public var body: some View {
        Text(isProtected ? String(repeating: maskCharacter, count: min(text.count, 8)) : text)
            .onReceive(viewModel.$authState) { authState in
                if !requiresAuth {
                    isProtected = false
                } else {
                    switch authState {
                    case .authenticated:
                        isProtected = false
                    case .unauthenticated, .loading:
                        isProtected = true
                    }
                }
            }
    }
}

@available(iOS 15.0, macOS 12.0, *)
public struct AuthProtectedImage: View {
    private let systemName: String
    @State private var isProtected: Bool
    private let fallbackSystemName: String
    @ObservedObject private var viewModel: AuthViewModel
    private let requiresAuth: Bool
    
    public init(
        systemName: String,
        viewModel: AuthViewModel,
        requiresAuth: Bool = true,
        fallbackSystemName: String = "eye.slash"
    ) {
        self.systemName = systemName
        self.fallbackSystemName = fallbackSystemName
        self.viewModel = viewModel
        self.requiresAuth = requiresAuth
        self._isProtected = State(initialValue: requiresAuth)
    }
    
    public var body: some View {
        Image(systemName: isProtected ? fallbackSystemName : systemName)
            .onReceive(viewModel.$authState) { authState in
                if !requiresAuth {
                    isProtected = false
                } else {
                    switch authState {
                    case .authenticated:
                        isProtected = false
                    case .unauthenticated, .loading:
                        isProtected = true
                    }
                }
            }
    }
}