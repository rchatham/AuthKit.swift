# AuthKit Documentation

Welcome to the comprehensive documentation for AuthKit.swift - a powerful Swift authentication library for iOS, macOS, and server-side Swift applications.

## 📚 Documentation Index

### Getting Started
- **[Getting Started Guide](./GETTING_STARTED.md)** - Step-by-step tutorial with real examples
- **[Main README](../README.md)** - Quick start guide and overview
- **[Installation Guide](../README.md#installation)** - SPM, Xcode, and dependency setup
- **[Basic Usage](../README.md#quick-start)** - Simple authentication flows

### Core Documentation
- **[API Reference](./API_REFERENCE.md)** - Complete API documentation
- **[Examples & Code Snippets](./EXAMPLES.md)** - Practical usage examples
- **[Server Test Report](../AUTH_SERVER_TEST_REPORT.md)** - Ruby server compatibility testing

### Platform-Specific Guides

#### iOS & macOS
- **[SwiftUI Integration](./EXAMPLES.md#swiftui-integration)** - Complete SwiftUI examples
- **[UIKit Integration](./EXAMPLES.md#uikit-integration)** - UIKit patterns and examples
- **[Example App](../Examples/AuthKitExample/)** - Complete iOS/macOS application

#### Command Line
- **[CLI Tool Documentation](../Examples/AuthCLI/README.md)** - Interactive command-line interface
- **[CLI Usage Examples](../Examples/AuthCLI/README.md#usage-examples)** - Practical CLI scenarios

#### Server-Side Swift
- **[Vapor Integration](./EXAMPLES.md#server-side-swift)** - Vapor framework integration
- **[Server Examples](../Examples/VaporAuthExample/)** - Complete server implementation

## 🏗️ Architecture Overview

AuthKit follows a modular, protocol-based architecture designed for flexibility and testability:

```
┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐
│   AuthKitUI     │    │   AuthManager   │    │   AuthClient    │
│ SwiftUI Views   │────│ State Manager   │────│ Core API Client │
└─────────────────┘    └─────────────────┘    └─────────────────┘
                                │                        │
                       ┌─────────────────┐    ┌─────────────────┐
                       │  TokenStorage   │    │ NetworkClient   │
                       │   (Keychain)    │    │  (URLSession)   │
                       └─────────────────┘    └─────────────────┘
```

### Core Components

| Component | Purpose | Protocol |
|-----------|---------|----------|
| **AuthClient** | Core authentication operations | `AuthClientProtocol` |
| **AuthManager** | High-level state management | `ObservableObject` |
| **TokenStorage** | Secure token persistence | `TokenStorage` |
| **NetworkClient** | HTTP networking abstraction | `NetworkClient` |
| **AuthKitUI** | SwiftUI authentication views | N/A |

## 🚀 Quick Navigation

### For Beginners
1. Start with the [Getting Started Guide](./GETTING_STARTED.md) 
2. Try the [CLI Tool](../Examples/AuthCLI/) for hands-on testing
3. Follow the [Step-by-Step Tutorial](./GETTING_STARTED.md#ios-app-integration)
4. Check out the [SwiftUI App](../Examples/AuthKitExample/)

### For iOS/macOS Developers
1. [SwiftUI Integration Guide](./EXAMPLES.md#swiftui-integration)
2. [AuthKitUI Components](./API_REFERENCE.md#swiftui-components)
3. [Complete iOS Example](../Examples/AuthKitExample/)
4. [State Management Patterns](./EXAMPLES.md#advanced-patterns)

### For Server Developers
1. [Server-Side Swift Examples](./EXAMPLES.md#server-side-swift)
2. [Vapor Integration](../Examples/VaporAuthExample/)
3. [API Reference](./API_REFERENCE.md)
4. [Network Client Customization](./EXAMPLES.md#advanced-patterns)

### For Testing & QA
1. [CLI Testing Tool](../Examples/AuthCLI/)
2. [Integration Test Report](../AUTH_SERVER_TEST_REPORT.md)
3. [Testing Examples](./EXAMPLES.md#testing-examples)
4. [Mock Implementations](./API_REFERENCE.md#testing-support)

## 📖 Key Features Documentation

### Authentication Flow
- **[Login/Registration](./EXAMPLES.md#basic-usage)** - User authentication
- **[Token Management](./EXAMPLES.md#token-management)** - Validation and refresh
- **[Profile Management](./EXAMPLES.md#user-profile-management)** - User data handling
- **[Admin Operations](./EXAMPLES.md#admin-operations)** - Administrative functions

### Platform Support
- **[Ruby Server Compatibility](../AUTH_SERVER_TEST_REPORT.md)** - Tested against Ruby auth servers
- **[OAuth Server Support](./API_REFERENCE.md#authendpoints)** - Standard OAuth integration
- **[Dual Format Handling](./API_REFERENCE.md#dual-format-response-handling)** - Automatic format detection

### Security Features
- **[Keychain Storage](./API_REFERENCE.md#keychaintokenstorage)** - Secure token persistence
- **[Token Validation](./API_REFERENCE.md#token-management)** - Automatic validation
- **[Error Handling](./EXAMPLES.md#error-handling)** - Comprehensive error management

## 🔧 Configuration Options

### Server Types
- **Ruby Servers**: Use `AuthEndpoints.rubyServer`
- **OAuth Servers**: Use `AuthEndpoints.default`
- **Custom APIs**: Create custom `AuthEndpoints`

### Storage Options
- **Keychain**: `KeychainTokenStorage` (recommended)
- **UserDefaults**: For testing only
- **Custom**: Implement `TokenStorage` protocol

### Network Clients
- **URLSession**: `URLSessionNetworkClient` (default)
- **Custom**: Implement `NetworkClient` protocol
- **Retry Logic**: Custom retry implementations

## 🧪 Testing & Validation

AuthKit includes comprehensive testing utilities and has been validated against real authentication servers:

- **✅ Unit Tests**: Complete test coverage for all components
- **✅ Integration Tests**: Tested against live Ruby authentication server
- **✅ Mock Support**: Built-in mocking for easy testing
- **✅ CLI Tool**: Interactive testing and validation

See the [Server Test Report](../AUTH_SERVER_TEST_REPORT.md) for detailed compatibility information.

## 📱 Platform Support

| Platform | Minimum Version | Status |
|----------|----------------|--------|
| iOS | 13.0+ | ✅ Fully Supported |
| macOS | 10.15+ | ✅ Fully Supported |
| tvOS | 13.0+ | ✅ Supported |
| watchOS | 6.0+ | ✅ Supported |
| Linux | Ubuntu 18.04+ | ✅ Server-Side |

## 🤝 Community & Support

### Getting Help
- **[GitHub Issues](https://github.com/yourusername/AuthKit.swift/issues)** - Bug reports and feature requests
- **[Discussions](https://github.com/yourusername/AuthKit.swift/discussions)** - Community discussions
- **[API Reference](./API_REFERENCE.md)** - Complete API documentation

### Contributing
- **[Contributing Guide](../README.md#contributing)** - How to contribute
- **[Example Applications](../Examples/)** - Reference implementations
- **[Testing Guide](./EXAMPLES.md#testing-examples)** - Testing patterns

## 📄 License & Legal

AuthKit is available under the MIT License. See the [LICENSE](../LICENSE) file for details.

---

**Need help?** Start with the [Main README](../README.md) or try the [CLI Tool](../Examples/AuthCLI/) for interactive testing.