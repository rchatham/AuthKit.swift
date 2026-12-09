#if !os(Linux)
import Foundation

/// A custom URLProtocol that automatically injects authentication tokens into all URLSession requests
@available(iOS 13.0, macOS 10.15, *)
public class AuthURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) private static var tokenProvider: (@Sendable () async throws -> String?)?
    nonisolated(unsafe) private static var shouldInterceptRequest: (@Sendable (URLRequest) -> Bool)?

    private var dataTask: URLSessionDataTask?

    /// Configuration for AuthURLProtocol
    public struct Configuration: Sendable {
        /// Closure that provides the current authentication token
        public let tokenProvider: @Sendable () async throws -> String?

        /// Optional closure to determine if a request should be intercepted
        /// Default behavior: intercepts all requests
        public let shouldInterceptRequest: (@Sendable (URLRequest) -> Bool)?

        public init(
            tokenProvider: @escaping @Sendable () async throws -> String?,
            shouldInterceptRequest: (@Sendable (URLRequest) -> Bool)? = nil
        ) {
            self.tokenProvider = tokenProvider
            self.shouldInterceptRequest = shouldInterceptRequest
        }
    }

    /// Register the custom URLProtocol to intercept all URLSession requests
    /// - Parameter configuration: Configuration with token provider and optional request filter
    public static func register(configuration: Configuration) {
        self.tokenProvider = configuration.tokenProvider
        self.shouldInterceptRequest = configuration.shouldInterceptRequest
        URLProtocol.registerClass(AuthURLProtocol.self)
    }

    /// Unregister the custom URLProtocol
    public static func unregister() {
        URLProtocol.unregisterClass(AuthURLProtocol.self)
        self.tokenProvider = nil
        self.shouldInterceptRequest = nil
    }

    // MARK: - URLProtocol Override Methods

    public override class func canInit(with request: URLRequest) -> Bool {
        // Don't intercept if we've already processed this request
        if URLProtocol.property(forKey: "AuthURLProtocol-Handled", in: request) != nil {
            return false
        }

        // Check if we should intercept this request
        if let shouldIntercept = shouldInterceptRequest {
            return shouldIntercept(request)
        }

        // Default: intercept all requests
        return true
    }

    public override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        return request
    }

    public override func startLoading() {
        guard let tokenProvider = Self.tokenProvider else {
            // No token provider configured, pass through
            passThrough()
            return
        }

        // Use Task to handle async token retrieval
        Task {
            do {
                let mutableRequest = (request as NSURLRequest).mutableCopy() as! NSMutableURLRequest

                // Mark request as handled to avoid infinite loops
                URLProtocol.setProperty(true, forKey: "AuthURLProtocol-Handled", in: mutableRequest)

                // Inject authentication token if available
                if let token = try await tokenProvider() {
                    mutableRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                }

                // Create and start the task
                let session = URLSession.shared
                let task = session.dataTask(with: mutableRequest as URLRequest) { [weak self] data, response, error in
                    guard let self = self else { return }

                    if let error = error {
                        self.client?.urlProtocol(self, didFailWithError: error)
                        return
                    }

                    if let response = response {
                        self.client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                    }

                    if let data = data {
                        self.client?.urlProtocol(self, didLoad: data)
                    }

                    self.client?.urlProtocolDidFinishLoading(self)
                }

                await MainActor.run {
                    self.dataTask = task
                    task.resume()
                }
            } catch {
                await MainActor.run {
                    self.client?.urlProtocol(self, didFailWithError: error)
                }
            }
        }
    }

    public override func stopLoading() {
        dataTask?.cancel()
        dataTask = nil
    }

    // MARK: - Private Methods

    private func passThrough() {
        let mutableRequest = (request as NSURLRequest).mutableCopy() as! NSMutableURLRequest
        URLProtocol.setProperty(true, forKey: "AuthURLProtocol-Handled", in: mutableRequest)

        let session = URLSession.shared
        let task = session.dataTask(with: mutableRequest as URLRequest) { [weak self] data, response, error in
            guard let self = self else { return }

            if let error = error {
                self.client?.urlProtocol(self, didFailWithError: error)
                return
            }

            if let response = response {
                self.client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            }

            if let data = data {
                self.client?.urlProtocol(self, didLoad: data)
            }

            self.client?.urlProtocolDidFinishLoading(self)
        }

        self.dataTask = task
        task.resume()
    }
}

// MARK: - AuthManager Extension

@available(iOS 13.0, macOS 10.15, *)
extension AuthManager {
    /// Register a custom URLProtocol that automatically injects auth tokens into ALL URLSession requests
    /// - Parameter shouldInterceptRequest: Optional closure to filter which requests should be intercepted
    ///
    /// **Warning**: This affects ALL URLSession requests in your app, including third-party libraries.
    /// Use `shouldInterceptRequest` to filter requests if needed.
    ///
    /// Example:
    /// ```swift
    /// authManager.registerCustomURLProtocol { request in
    ///     // Only intercept requests to your API
    ///     return request.url?.host == "api.example.com"
    /// }
    /// ```
    public func registerCustomURLProtocol(
        shouldInterceptRequest: (@Sendable (URLRequest) -> Bool)? = nil
    ) {
        let configuration = AuthURLProtocol.Configuration(
            tokenProvider: { [weak self] in
                return self?.currentToken?.accessToken
            },
            shouldInterceptRequest: shouldInterceptRequest
        )

        AuthURLProtocol.register(configuration: configuration)
    }

    /// Unregister the custom URLProtocol
    public func unregisterCustomURLProtocol() {
        AuthURLProtocol.unregister()
    }
}

// MARK: - Advanced URLProtocol with Retry Logic

/// An advanced URLProtocol that includes retry logic for 401 responses
@available(iOS 13.0, macOS 10.15, *)
public class AdvancedAuthURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) private static var tokenProvider: (@Sendable () async throws -> String?)?
    nonisolated(unsafe) private static var onTokenRefresh: (@Sendable () async throws -> Void)?
    nonisolated(unsafe) private static var onUnauthorized: (@Sendable (String?) async throws -> Bool)?
    nonisolated(unsafe) private static var shouldInterceptRequest: (@Sendable (URLRequest) -> Bool)?

    private var dataTask: URLSessionDataTask?
    private var hasRetried = false

    /// Configuration for AdvancedAuthURLProtocol
    public struct Configuration: Sendable {
        public let tokenProvider: @Sendable () async throws -> String?
        public let onTokenRefresh: (@Sendable () async throws -> Void)?
        /// Called with the token a rejected request was sent with (nil when it
        /// had none). Returns whether to send the request again. Takes
        /// precedence over ``onTokenRefresh`` when both are set.
        public let onUnauthorized: (@Sendable (_ rejectedToken: String?) async throws -> Bool)?
        public let shouldInterceptRequest: (@Sendable (URLRequest) -> Bool)?

        public init(
            tokenProvider: @escaping @Sendable () async throws -> String?,
            onTokenRefresh: (@Sendable () async throws -> Void)? = nil,
            shouldInterceptRequest: (@Sendable (URLRequest) -> Bool)? = nil
        ) {
            self.tokenProvider = tokenProvider
            self.onTokenRefresh = onTokenRefresh
            self.onUnauthorized = nil
            self.shouldInterceptRequest = shouldInterceptRequest
        }

        /// Creates a configuration whose 401 handler sees the rejected token,
        /// so it can refresh only when that token is still the current one.
        public init(
            tokenProvider: @escaping @Sendable () async throws -> String?,
            onUnauthorized: @escaping @Sendable (_ rejectedToken: String?) async throws -> Bool,
            shouldInterceptRequest: (@Sendable (URLRequest) -> Bool)? = nil
        ) {
            self.tokenProvider = tokenProvider
            self.onTokenRefresh = nil
            self.onUnauthorized = onUnauthorized
            self.shouldInterceptRequest = shouldInterceptRequest
        }
    }

    public static func register(configuration: Configuration) {
        self.tokenProvider = configuration.tokenProvider
        self.onTokenRefresh = configuration.onTokenRefresh
        self.onUnauthorized = configuration.onUnauthorized
        self.shouldInterceptRequest = configuration.shouldInterceptRequest
        URLProtocol.registerClass(AdvancedAuthURLProtocol.self)
    }

    public static func unregister() {
        URLProtocol.unregisterClass(AdvancedAuthURLProtocol.self)
        self.tokenProvider = nil
        self.onTokenRefresh = nil
        self.onUnauthorized = nil
        self.shouldInterceptRequest = nil
    }

    public override class func canInit(with request: URLRequest) -> Bool {
        if URLProtocol.property(forKey: "AdvancedAuthURLProtocol-Handled", in: request) != nil {
            return false
        }

        if let shouldIntercept = shouldInterceptRequest {
            return shouldIntercept(request)
        }

        return true
    }

    public override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        return request
    }

    public override func startLoading() {
        guard let tokenProvider = Self.tokenProvider else {
            passThrough()
            return
        }

        Task {
            await performRequest(tokenProvider: tokenProvider, retry: true)
        }
    }

    public override func stopLoading() {
        dataTask?.cancel()
        dataTask = nil
    }

    private func performRequest(tokenProvider: @escaping () async throws -> String?, retry: Bool) async {
        do {
            let mutableRequest = (request as NSURLRequest).mutableCopy() as! NSMutableURLRequest
            URLProtocol.setProperty(true, forKey: "AdvancedAuthURLProtocol-Handled", in: mutableRequest)

            let sentToken = try await tokenProvider()
            if let token = sentToken {
                mutableRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            }

            let session = URLSession.shared
            let task = session.dataTask(with: mutableRequest as URLRequest) { [weak self] data, response, error in
                guard let self = self else { return }

                if let error = error {
                    self.client?.urlProtocol(self, didFailWithError: error)
                    return
                }

                let deliver = {
                    if let response = response {
                        self.client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                    }

                    if let data = data {
                        self.client?.urlProtocol(self, didLoad: data)
                    }

                    self.client?.urlProtocolDidFinishLoading(self)
                }

                // Check for 401 and retry if we haven't already
                if let httpResponse = response as? HTTPURLResponse,
                   httpResponse.statusCode == 401,
                   retry,
                   !self.hasRetried,
                   Self.onUnauthorized != nil || Self.onTokenRefresh != nil {

                    self.hasRetried = true
                    let onUnauthorized = Self.onUnauthorized
                    let onRefresh = Self.onTokenRefresh

                    // Ask whether the rejected token's session should be refreshed, then retry
                    Task {
                        do {
                            let shouldRetry: Bool
                            if let onUnauthorized {
                                // The handler sees the token this request was sent
                                // with, so it can ignore a 401 for a replaced session.
                                shouldRetry = try await onUnauthorized(sentToken)
                            } else {
                                try await onRefresh?()
                                shouldRetry = true
                            }
                            if shouldRetry {
                                await self.performRequest(tokenProvider: tokenProvider, retry: false)
                            } else {
                                await MainActor.run { deliver() }
                            }
                        } catch {
                            await MainActor.run {
                                self.client?.urlProtocol(self, didFailWithError: error)
                            }
                        }
                    }
                    return
                }

                deliver()
            }

            await MainActor.run {
                self.dataTask = task
                task.resume()
            }
        } catch {
            await MainActor.run {
                self.client?.urlProtocol(self, didFailWithError: error)
            }
        }
    }

    private func passThrough() {
        let mutableRequest = (request as NSURLRequest).mutableCopy() as! NSMutableURLRequest
        URLProtocol.setProperty(true, forKey: "AdvancedAuthURLProtocol-Handled", in: mutableRequest)

        let session = URLSession.shared
        let task = session.dataTask(with: mutableRequest as URLRequest) { [weak self] data, response, error in
            guard let self = self else { return }

            if let error = error {
                self.client?.urlProtocol(self, didFailWithError: error)
                return
            }

            if let response = response {
                self.client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            }

            if let data = data {
                self.client?.urlProtocol(self, didLoad: data)
            }

            self.client?.urlProtocolDidFinishLoading(self)
        }

        self.dataTask = task
        task.resume()
    }
}

@available(iOS 13.0, macOS 10.15, *)
extension AuthManager {
    /// Register an advanced URLProtocol with automatic token refresh on 401 responses
    /// - Parameter shouldInterceptRequest: Optional closure to filter which requests should be intercepted
    ///
    /// This version automatically refreshes tokens when a 401 response is received and retries the request.
    public func registerAdvancedURLProtocol(
        shouldInterceptRequest: (@Sendable (URLRequest) -> Bool)? = nil
    ) {
        AdvancedAuthURLProtocol.register(
            configuration: advancedURLProtocolConfiguration(shouldInterceptRequest: shouldInterceptRequest))
    }

    /// The configuration both URLProtocol entry points register.
    ///
    /// A `URLProtocol` cannot carry a credential snapshot, so refresh is scoped
    /// by bearer text: a 401 refreshes only if the token the request was sent
    /// with is still the current one. A replacement session that happens to hold
    /// an identical token cannot be told apart at this layer.
    func advancedURLProtocolConfiguration(
        shouldInterceptRequest: (@Sendable (URLRequest) -> Bool)?
    ) -> AdvancedAuthURLProtocol.Configuration {
        AdvancedAuthURLProtocol.Configuration(
            tokenProvider: { [weak self] in
                return self?.currentToken?.accessToken
            },
            onUnauthorized: { [weak self] rejectedToken in
                guard let self, let rejectedToken else { return false }
                return try await self.refreshSession(rejectedAccessToken: rejectedToken)
            },
            shouldInterceptRequest: shouldInterceptRequest
        )
    }

    /// Unregister the advanced URLProtocol
    public func unregisterAdvancedURLProtocol() {
        AdvancedAuthURLProtocol.unregister()
    }
}
#endif
