import Foundation

/// Options for configuring authenticated URLSession configurations
public struct SessionConfigurationOptions {
    /// Whether to automatically retry on 401 responses (uses AdvancedAuthURLProtocol)
    public var retryOn401: Bool

    /// Request timeout interval in seconds
    public var timeoutInterval: TimeInterval

    /// Additional headers to include in all requests
    public var additionalHeaders: [String: String]

    /// Filter to determine which requests to intercept (nil = all requests)
    public var requestFilter: (@Sendable (URLRequest) -> Bool)?

    public init(
        retryOn401: Bool = true,
        timeoutInterval: TimeInterval = 60,
        additionalHeaders: [String: String] = [:],
        requestFilter: (@Sendable (URLRequest) -> Bool)? = nil
    ) {
        self.retryOn401 = retryOn401
        self.timeoutInterval = timeoutInterval
        self.additionalHeaders = additionalHeaders
        self.requestFilter = requestFilter
    }

    /// Default configuration options
    public static var `default`: SessionConfigurationOptions { .init() }
}

// MARK: - AuthManager Extension

@available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
extension AuthManager {
    /// Create a URLSessionConfiguration with authentication protocols registered
    ///
    /// This configuration can be used with any networking library that accepts
    /// URLSessionConfiguration (Alamofire, custom SDKs, etc.)
    ///
    /// **Usage with Alamofire:**
    /// ```swift
    /// let config = authManager.createAuthenticatedConfiguration()
    /// let session = Session(configuration: config)
    /// session.request("https://api.example.com/users").response { ... }
    /// // Requests are automatically authenticated!
    /// ```
    ///
    /// **Usage with URLSession:**
    /// ```swift
    /// let config = authManager.createAuthenticatedConfiguration()
    /// let session = URLSession(configuration: config)
    /// let (data, response) = try await session.data(from: url)
    /// // Authorization header is automatically added
    /// ```
    ///
    /// **With custom options:**
    /// ```swift
    /// let options = SessionConfigurationOptions(
    ///     retryOn401: true,
    ///     timeoutInterval: 30,
    ///     additionalHeaders: ["X-API-Version": "2"],
    ///     requestFilter: { $0.url?.host == "api.example.com" }
    /// )
    /// let config = authManager.createAuthenticatedConfiguration(options: options)
    /// ```
    ///
    /// - Parameters:
    ///   - base: The base URLSessionConfiguration to modify (defaults to `.default`)
    ///   - options: Configuration options for timeout, headers, and behavior
    /// - Returns: A URLSessionConfiguration with auth protocol classes registered
    ///
    /// - Warning: The returned configuration affects all requests made through
    ///   URLSessions created with it. Use `requestFilter` in options to limit
    ///   which requests receive authentication headers.
    public func createAuthenticatedConfiguration(
        from base: URLSessionConfiguration = .default,
        options: SessionConfigurationOptions = .default
    ) -> URLSessionConfiguration {
        // Configure the auth protocol before creating the configuration
        // This sets up the static token provider and filters
        if options.retryOn401 {
            AdvancedAuthURLProtocol.register(
                configuration: advancedURLProtocolConfiguration(shouldInterceptRequest: options.requestFilter))
        } else {
            let protocolConfig = AuthURLProtocol.Configuration(
                tokenProvider: { [weak self] in
                    return self?.currentToken?.accessToken
                },
                shouldInterceptRequest: options.requestFilter
            )
            AuthURLProtocol.register(configuration: protocolConfig)
        }

        // Get protocol classes from base configuration
        var protocolClasses = base.protocolClasses ?? []

        // Insert our auth protocol at the front for priority
        if options.retryOn401 {
            protocolClasses.insert(AdvancedAuthURLProtocol.self, at: 0)
        } else {
            protocolClasses.insert(AuthURLProtocol.self, at: 0)
        }

        // Apply configuration
        base.protocolClasses = protocolClasses
        base.timeoutIntervalForRequest = options.timeoutInterval

        // Apply additional headers
        var headers = base.httpAdditionalHeaders as? [String: String] ?? [:]
        for (key, value) in options.additionalHeaders {
            headers[key] = value
        }
        if !headers.isEmpty {
            base.httpAdditionalHeaders = headers
        }

        return base
    }
}
