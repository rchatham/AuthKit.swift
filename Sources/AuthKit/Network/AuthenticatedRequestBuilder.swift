import Foundation

/// A builder for constructing authenticated HTTP requests
///
/// `AuthenticatedRequestBuilder` provides a fluent API for building URLRequests
/// with authentication tokens automatically injected.
///
/// Example:
/// ```swift
/// let request = try AuthenticatedRequestBuilder(token: authManager.currentToken!)
///     .url(URL(string: "https://api.example.com/users")!)
///     .method(.POST)
///     .jsonBody(["name": "John", "email": "john@example.com"])
///     .header("X-Custom-Header", "value")
///     .build()
/// ```
@available(iOS 13.0, macOS 10.15, *)
public class AuthenticatedRequestBuilder {

    private let token: AuthToken
    private var requestURL: URL?
    private var httpMethod: HTTPMethod = .GET
    private var headers: [String: String] = [:]
    private var body: Data?
    private var timeoutInterval: TimeInterval = 60
    private var cachePolicy: URLRequest.CachePolicy = .useProtocolCachePolicy

    /// Create a new request builder with an authentication token
    ///
    /// - Parameter token: The authentication token to use for requests
    public init(token: AuthToken) {
        self.token = token
    }

    /// Set the URL for the request
    ///
    /// - Parameter url: The full URL to request
    /// - Returns: Self for chaining
    @discardableResult
    public func url(_ url: URL) -> Self {
        self.requestURL = url
        return self
    }

    /// Set the HTTP method for the request
    ///
    /// - Parameter method: The HTTP method to use
    /// - Returns: Self for chaining
    @discardableResult
    public func method(_ method: HTTPMethod) -> Self {
        self.httpMethod = method
        return self
    }

    /// Add a header to the request
    ///
    /// - Parameters:
    ///   - name: The header name
    ///   - value: The header value
    /// - Returns: Self for chaining
    @discardableResult
    public func header(_ name: String, _ value: String) -> Self {
        headers[name] = value
        return self
    }

    /// Add multiple headers to the request
    ///
    /// - Parameter headers: Dictionary of headers to add
    /// - Returns: Self for chaining
    @discardableResult
    public func headers(_ headers: [String: String]) -> Self {
        for (name, value) in headers {
            self.headers[name] = value
        }
        return self
    }

    /// Set the request body as raw Data
    ///
    /// - Parameter data: The raw data to send
    /// - Returns: Self for chaining
    @discardableResult
    public func body(_ data: Data) -> Self {
        self.body = data
        return self
    }

    /// Set the request body as JSON-encoded Encodable
    ///
    /// - Parameter value: The value to encode as JSON
    /// - Returns: Self for chaining
    /// - Throws: Encoding errors
    @discardableResult
    public func jsonBody<T: Encodable>(_ value: T) throws -> Self {
        self.body = try JSONEncoder().encode(value)
        if headers["Content-Type"] == nil {
            headers["Content-Type"] = "application/json"
        }
        return self
    }

    /// Set the request body from a dictionary
    ///
    /// - Parameter dictionary: Dictionary to encode as JSON
    /// - Returns: Self for chaining
    /// - Throws: Serialization errors
    @discardableResult
    public func jsonBody(_ dictionary: [String: Any]) throws -> Self {
        self.body = try JSONSerialization.data(withJSONObject: dictionary)
        if headers["Content-Type"] == nil {
            headers["Content-Type"] = "application/json"
        }
        return self
    }

    /// Set the timeout interval for the request
    ///
    /// - Parameter interval: The timeout interval in seconds
    /// - Returns: Self for chaining
    @discardableResult
    public func timeout(_ interval: TimeInterval) -> Self {
        self.timeoutInterval = interval
        return self
    }

    /// Set the cache policy for the request
    ///
    /// - Parameter policy: The cache policy to use
    /// - Returns: Self for chaining
    @discardableResult
    public func cachePolicy(_ policy: URLRequest.CachePolicy) -> Self {
        self.cachePolicy = policy
        return self
    }

    /// Build the URLRequest with all configured options
    ///
    /// - Returns: A configured URLRequest with authentication token
    /// - Throws: `AuthError.invalidURL` if URL is not set
    public func build() throws -> URLRequest {
        guard let url = requestURL else {
            throw AuthError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = httpMethod.rawValue
        request.httpBody = body
        request.timeoutInterval = timeoutInterval
        request.cachePolicy = cachePolicy

        // Set authorization header
        request.setValue(token.authorizationHeader, forHTTPHeaderField: "Authorization")

        // Set accept header if not already set
        if headers["Accept"] == nil {
            request.setValue("application/json", forHTTPHeaderField: "Accept")
        }

        // Add custom headers
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }

        return request
    }
}

// MARK: - Convenience Static Methods

@available(iOS 13.0, macOS 10.15, *)
extension AuthenticatedRequestBuilder {

    /// Create a GET request builder
    ///
    /// - Parameters:
    ///   - url: The URL to request
    ///   - token: The authentication token
    /// - Returns: A configured request builder
    public static func get(_ url: URL, token: AuthToken) -> AuthenticatedRequestBuilder {
        return AuthenticatedRequestBuilder(token: token)
            .url(url)
            .method(.GET)
    }

    /// Create a POST request builder
    ///
    /// - Parameters:
    ///   - url: The URL to request
    ///   - token: The authentication token
    /// - Returns: A configured request builder
    public static func post(_ url: URL, token: AuthToken) -> AuthenticatedRequestBuilder {
        return AuthenticatedRequestBuilder(token: token)
            .url(url)
            .method(.POST)
    }

    /// Create a PUT request builder
    ///
    /// - Parameters:
    ///   - url: The URL to request
    ///   - token: The authentication token
    /// - Returns: A configured request builder
    public static func put(_ url: URL, token: AuthToken) -> AuthenticatedRequestBuilder {
        return AuthenticatedRequestBuilder(token: token)
            .url(url)
            .method(.PUT)
    }

    /// Create a PATCH request builder
    ///
    /// - Parameters:
    ///   - url: The URL to request
    ///   - token: The authentication token
    /// - Returns: A configured request builder
    public static func patch(_ url: URL, token: AuthToken) -> AuthenticatedRequestBuilder {
        return AuthenticatedRequestBuilder(token: token)
            .url(url)
            .method(.PATCH)
    }

    /// Create a DELETE request builder
    ///
    /// - Parameters:
    ///   - url: The URL to request
    ///   - token: The authentication token
    /// - Returns: A configured request builder
    public static func delete(_ url: URL, token: AuthToken) -> AuthenticatedRequestBuilder {
        return AuthenticatedRequestBuilder(token: token)
            .url(url)
            .method(.DELETE)
    }
}

// MARK: - AuthManager Extension for Builder Access

@available(iOS 13.0, macOS 10.15, *)
extension AuthManager {

    /// Create a request builder using the current authentication token
    ///
    /// Example:
    /// ```swift
    /// let request = try authManager.requestBuilder()
    ///     .url(URL(string: "https://api.example.com/data")!)
    ///     .method(.POST)
    ///     .jsonBody(myData)
    ///     .build()
    ///
    /// let (data, response) = try await URLSession.shared.data(for: request)
    /// ```
    ///
    /// - Returns: An `AuthenticatedRequestBuilder` configured with the current token
    /// - Throws: `AuthError.noToken` if not authenticated
    public func requestBuilder() throws -> AuthenticatedRequestBuilder {
        guard let token = currentToken else {
            throw AuthError.noToken
        }
        return AuthenticatedRequestBuilder(token: token)
    }
}
