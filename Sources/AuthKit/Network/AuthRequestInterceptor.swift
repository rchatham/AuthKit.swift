import Foundation

/// Protocol for intercepting and modifying requests before they are sent
public protocol AuthRequestInterceptor {
    /// Called before a request is sent, allowing modification
    /// - Parameter request: The request to be modified
    /// - Returns: The modified request
    func adapt(_ request: URLRequest) async throws -> URLRequest

    /// Called when a request fails, allowing retry logic
    /// - Parameters:
    ///   - request: The original request
    ///   - response: The HTTP response received
    ///   - error: The error that occurred, if any
    /// - Returns: Whether the request should be retried
    func retry(
        _ request: URLRequest,
        for response: HTTPURLResponse,
        dueTo error: Error?
    ) async -> Bool
}

/// A default implementation of AuthRequestInterceptor that adds authentication headers
@available(iOS 13.0, macOS 10.15, *)
public class DefaultAuthRequestInterceptor: AuthRequestInterceptor {
    private let tokenProvider: () async throws -> String?
    private let onUnauthorized: ((URLRequest) async throws -> Bool)?

    public init(
        tokenProvider: @escaping () async throws -> String?,
        onTokenRefresh: (() async throws -> Void)? = nil
    ) {
        self.tokenProvider = tokenProvider
        if let onTokenRefresh {
            self.onUnauthorized = { _ in
                try await onTokenRefresh()
                return true
            }
        } else {
            self.onUnauthorized = nil
        }
    }

    /// Creates an interceptor whose 401 handler sees the rejected request.
    ///
    /// The handler can read the `Authorization` header the request was sent
    /// with and refresh only if that credential is still the current one.
    /// - Parameters:
    ///   - tokenProvider: Provides the current access token.
    ///   - onUnauthorized: Called with a request that received a 401. Return
    ///     whether to send the request again.
    public init(
        tokenProvider: @escaping () async throws -> String?,
        onUnauthorized: @escaping (URLRequest) async throws -> Bool
    ) {
        self.tokenProvider = tokenProvider
        self.onUnauthorized = onUnauthorized
    }

    public func adapt(_ request: URLRequest) async throws -> URLRequest {
        var modifiedRequest = request

        // Add authentication header if token is available
        if let token = try await tokenProvider() {
            modifiedRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        return modifiedRequest
    }

    public func retry(
        _ request: URLRequest,
        for response: HTTPURLResponse,
        dueTo error: Error?
    ) async -> Bool {
        // Retry on 401 Unauthorized if we have a handler and it asks for one
        guard response.statusCode == 401, let onUnauthorized else { return false }
        do {
            return try await onUnauthorized(request)
        } catch {
            return false // Don't retry if refresh failed
        }
    }
}

/// Extension to create an interceptor from AuthManager
@available(iOS 13.0, macOS 10.15, *)
extension AuthManager {
    /// Create a default auth request interceptor
    /// - Returns: A DefaultAuthRequestInterceptor configured with the auth manager
    ///
    /// On a 401 the interceptor refreshes only if the bearer the request was
    /// sent with is still the current one, so a late response can never refresh
    /// a session that replaced it. An interceptor sees only the bearer text; use
    /// ``SessionScopedAuthorizer`` for full session identity.
    public func createRequestInterceptor() -> DefaultAuthRequestInterceptor {
        return DefaultAuthRequestInterceptor(
            tokenProvider: { [weak self] in
                await self?.currentAccessToken()
            },
            onUnauthorized: { [weak self] request in
                guard let self, let rejected = request.bearerToken else { return false }
                return try await self.refreshSession(rejectedAccessToken: rejected)
            }
        )
    }
}

/// An advanced URLSession wrapper that uses interceptors
@available(iOS 13.0, macOS 10.15, *)
public class InterceptedURLSession {
    private let session: URLSession
    private let interceptor: AuthRequestInterceptor?
    private let scopedSender: ScopedWrapperSender?
    private let maxRetryCount: Int

    /// - Parameters:
    ///   - configuration: The URLSessionConfiguration to use (defaults to .default)
    ///   - interceptor: Adapts each request and decides whether to retry it
    ///   - maxRetryCount: The most times one request is sent again, however
    ///     often the interceptor asks. Defaults to 1.
    public init(
        configuration: URLSessionConfiguration = .default,
        interceptor: AuthRequestInterceptor,
        maxRetryCount: Int = 1
    ) {
        self.session = URLSession(configuration: configuration)
        self.interceptor = interceptor
        self.scopedSender = nil
        self.maxRetryCount = max(0, maxRetryCount)
    }

    /// Creates a session whose credentials and 401 recovery come from `scopedSender`.
    init(configuration: URLSessionConfiguration, scopedSender: ScopedWrapperSender) {
        self.session = URLSession(configuration: configuration)
        self.interceptor = nil
        self.scopedSender = scopedSender
        self.maxRetryCount = 1
    }

    /// Perform a data request with interception
    ///
    /// A request is retried at most `maxRetryCount` times. The last response is
    /// returned even when the interceptor would retry again.
    /// - Parameter request: The URLRequest to perform
    /// - Returns: A tuple containing the response data and URLResponse
    public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        if let scopedSender {
            return try await scopedSender.send(
                retryOn401: true,
                carriesOwnAuthorization: request.value(forHTTPHeaderField: "Authorization") != nil
            ) { authorizationHeader in
                var authorized = request
                if let authorizationHeader {
                    authorized.setValue(authorizationHeader, forHTTPHeaderField: "Authorization")
                }
                return try await self.session.compatibleData(for: authorized)
            }
        }
        guard let interceptor else {
            return try await session.compatibleData(for: request)
        }

        var retries = 0
        while true {
            // Adapt the original request again on every attempt
            let adaptedRequest = try await interceptor.adapt(request)
            let (data, response) = try await session.compatibleData(for: adaptedRequest)

            guard retries < maxRetryCount,
                  let httpResponse = response as? HTTPURLResponse,
                  await interceptor.retry(adaptedRequest, for: httpResponse, dueTo: nil)
            else {
                return (data, response)
            }
            retries += 1
        }
    }

    /// Perform a data request with interception
    /// - Parameter url: The URL to request
    /// - Returns: A tuple containing the response data and URLResponse
    public func data(from url: URL) async throws -> (Data, URLResponse) {
        let request = URLRequest(url: url)
        return try await data(for: request)
    }

    /// Access the underlying URLSession
    public var underlyingSession: URLSession {
        return session
    }

    // MARK: - Enhanced HTTP Methods

    /// Perform an intercepted request with specified HTTP method
    /// - Parameters:
    ///   - url: The URL to request
    ///   - method: HTTP method (GET, POST, PUT, PATCH, DELETE)
    ///   - headers: Additional headers to include
    ///   - body: Optional request body data
    /// - Returns: Response data and URLResponse
    public func request(
        _ url: URL,
        method: HTTPMethod = .GET,
        headers: [String: String]? = nil,
        body: Data? = nil
    ) async throws -> (Data, URLResponse) {
        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        request.httpBody = body

        // Apply custom headers
        headers?.forEach { key, value in
            request.setValue(value, forHTTPHeaderField: key)
        }

        // Set default content-type for body requests if not already set
        if body != nil && request.value(forHTTPHeaderField: "Content-Type") == nil {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        return try await data(for: request)
    }

    // MARK: - Convenience Methods

    /// Perform an intercepted GET request
    public func get(_ url: URL, headers: [String: String]? = nil) async throws -> (Data, URLResponse) {
        try await request(url, method: .GET, headers: headers)
    }

    /// Perform an intercepted POST request
    public func post(_ url: URL, body: Data? = nil, headers: [String: String]? = nil) async throws -> (Data, URLResponse) {
        try await request(url, method: .POST, headers: headers, body: body)
    }

    /// Perform an intercepted PUT request
    public func put(_ url: URL, body: Data? = nil, headers: [String: String]? = nil) async throws -> (Data, URLResponse) {
        try await request(url, method: .PUT, headers: headers, body: body)
    }

    /// Perform an intercepted PATCH request
    public func patch(_ url: URL, body: Data? = nil, headers: [String: String]? = nil) async throws -> (Data, URLResponse) {
        try await request(url, method: .PATCH, headers: headers, body: body)
    }

    /// Perform an intercepted DELETE request
    public func delete(_ url: URL, headers: [String: String]? = nil) async throws -> (Data, URLResponse) {
        try await request(url, method: .DELETE, headers: headers)
    }
}

/// Extension to create an InterceptedURLSession from AuthManager
@available(iOS 13.0, macOS 10.15, *)
extension AuthManager {
    /// Create an intercepted URLSession with automatic auth handling
    /// - Parameters:
    ///   - configuration: The URLSessionConfiguration to use (defaults to .default)
    ///   - interceptor: Optional custom interceptor. Without one, a 401 refreshes
    ///     only the session the request was sent for and retries once; a repeated
    ///     401 never signs the user out, and a request that already has an
    ///     `Authorization` header is sent unchanged.
    /// - Returns: An InterceptedURLSession instance
    public func createInterceptedURLSession(
        configuration: URLSessionConfiguration = .default,
        interceptor: AuthRequestInterceptor? = nil
    ) -> InterceptedURLSession {
        guard let interceptor else {
            // Without a custom interceptor, 401 recovery is scoped to the
            // session each request was sent for.
            return InterceptedURLSession(
                configuration: configuration,
                scopedSender: ScopedWrapperSender(authority: self, logger: logger)
            )
        }
        return InterceptedURLSession(configuration: configuration, interceptor: interceptor)
    }
}

extension URLRequest {
    /// The token in a `Bearer` Authorization header, or nil when there is none.
    var bearerToken: String? {
        guard let header = value(forHTTPHeaderField: "Authorization") else { return nil }
        let prefix = "bearer "
        guard header.lowercased().hasPrefix(prefix) else { return nil }
        let token = header.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
        return token.isEmpty ? nil : token
    }
}
