import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A URLSession wrapper that automatically injects authentication tokens into requests
@available(iOS 13.0, macOS 10.15, *)
public class AuthenticatedURLSession {
    private let session: URLSession
    private let tokenProvider: () async throws -> String?
    private let onUnauthorized: (() async -> Void)?
    /// Set when the session was created by an `AuthManager`: 401 recovery is
    /// then scoped to the session each request was sent for.
    private let scopedSender: ScopedWrapperSender?

    // MARK: - Inspector Support

    /// Actor for thread-safe inspector management
    private actor InspectorManager {
        private var inspectors: [RequestResponseInspector] = []

        func add(_ inspector: RequestResponseInspector) {
            inspectors.append(inspector)
        }

        func remove(identifier: String) {
            inspectors.removeAll { $0.identifier == identifier }
        }

        func removeAll() {
            inspectors.removeAll()
        }

        func getAll() -> [RequestResponseInspector] {
            return inspectors
        }

        func getIdentifiers() -> [String] {
            return inspectors.map { $0.identifier }
        }
    }

    private let inspectorManager = InspectorManager()

    /// Create an authenticated URLSession
    /// - Parameters:
    ///   - configuration: The URLSessionConfiguration to use (defaults to .default)
    ///   - tokenProvider: A closure that provides the current authentication token
    ///   - onUnauthorized: Optional closure called when a 401 response is received
    public init(
        configuration: URLSessionConfiguration = .default,
        tokenProvider: @escaping () async throws -> String?,
        onUnauthorized: (() async -> Void)? = nil
    ) {
        self.session = URLSession(configuration: configuration)
        self.tokenProvider = tokenProvider
        self.onUnauthorized = onUnauthorized
        self.scopedSender = nil
    }

    /// Creates a session whose credentials and 401 recovery come from `scopedSender`.
    init(configuration: URLSessionConfiguration, scopedSender: ScopedWrapperSender) {
        self.session = URLSession(configuration: configuration)
        self.tokenProvider = { nil }
        self.onUnauthorized = nil
        self.scopedSender = scopedSender
    }

    /// Sends a request through whichever credential source this session has.
    ///
    /// With closures, the token provider is asked before each attempt and the
    /// unauthorized handler runs once before a single retry. With a scoped
    /// sender, recovery is limited to the session the request was sent for, and
    /// a request that brought its own `Authorization` header is sent unchanged.
    /// Either way a final 401 response is returned to the caller, not thrown.
    private func authorized<Output>(
        retryOn401: Bool,
        carriesOwnAuthorization: Bool,
        using send: (_ authorizationHeader: String?) async throws -> (Output, URLResponse)
    ) async throws -> (Output, URLResponse) {
        if let scopedSender {
            return try await scopedSender.send(
                retryOn401: retryOn401, carriesOwnAuthorization: carriesOwnAuthorization, using: send)
        }

        let first = try await send(try await tokenProvider().map { "Bearer \($0)" })
        guard retryOn401,
              let onUnauthorized,
              (first.1 as? HTTPURLResponse)?.statusCode == 401
        else {
            return first
        }
        // Call the unauthorized handler (e.g., refresh token), then retry once.
        await onUnauthorized()
        return try await send(try await tokenProvider().map { "Bearer \($0)" })
    }

    /// Perform a data request with automatic token injection
    /// - Parameters:
    ///   - request: The URLRequest to perform
    ///   - retryOn401: Whether to retry the request after calling onUnauthorized (default: true)
    /// - Returns: A tuple containing the response data and URLResponse
    public func data(
        for request: URLRequest,
        retryOn401: Bool = true
    ) async throws -> (Data, URLResponse) {
        try await authorized(
            retryOn401: retryOn401,
            carriesOwnAuthorization: request.value(forHTTPHeaderField: "Authorization") != nil
        ) { authorizationHeader in
            var authenticatedRequest = request
            let startTime = Date()

            // Get current inspectors (thread-safe copy)
            let currentInspectors = await self.inspectorManager.getAll()

            // Run request inspectors
            for inspector in currentInspectors {
                guard let modifiedRequest = await inspector.willSend(authenticatedRequest) else {
                    // Inspector cancelled the request
                    throw URLError(.cancelled)
                }
                authenticatedRequest = modifiedRequest
            }

            // Inject token
            if let authorizationHeader {
                authenticatedRequest.setValue(authorizationHeader, forHTTPHeaderField: "Authorization")
            }

            let (data, response) = try await self.session.compatibleData(for: authenticatedRequest)
            let duration = Date().timeIntervalSince(startTime)

            // Run response inspectors
            if let httpResponse = response as? HTTPURLResponse {
                for inspector in currentInspectors {
                    await inspector.didReceive(
                        response: httpResponse,
                        data: data,
                        for: authenticatedRequest,
                        duration: duration
                    )
                }
            }

            return (data, response)
        }
    }

    /// Perform a data request with automatic token injection
    /// - Parameters:
    ///   - url: The URL to request
    ///   - retryOn401: Whether to retry the request after calling onUnauthorized (default: true)
    /// - Returns: A tuple containing the response data and URLResponse
    public func data(
        from url: URL,
        retryOn401: Bool = true
    ) async throws -> (Data, URLResponse) {
        let request = URLRequest(url: url)
        return try await data(for: request, retryOn401: retryOn401)
    }

    /// Perform an upload request with automatic token injection
    /// - Parameters:
    ///   - request: The URLRequest to perform
    ///   - bodyData: The data to upload
    ///   - retryOn401: Whether to retry the request after calling onUnauthorized (default: true)
    /// - Returns: A tuple containing the response data and URLResponse
    public func upload(
        for request: URLRequest,
        from bodyData: Data,
        retryOn401: Bool = true
    ) async throws -> (Data, URLResponse) {
        try await authorized(
            retryOn401: retryOn401,
            carriesOwnAuthorization: request.value(forHTTPHeaderField: "Authorization") != nil
        ) { authorizationHeader in
            var authenticatedRequest = request
            if let authorizationHeader {
                authenticatedRequest.setValue(authorizationHeader, forHTTPHeaderField: "Authorization")
            }
            return try await self.session.compatibleUpload(for: authenticatedRequest, from: bodyData)
        }
    }

    /// Access the underlying URLSession
    public var underlyingSession: URLSession {
        return session
    }

    // MARK: - Inspector Management

    /// Add an inspector to observe and modify requests/responses
    /// - Parameter inspector: The inspector to add
    ///
    /// Inspectors are called in the order they are added:
    /// - Request inspectors run before the request is sent
    /// - Response inspectors run after the response is received
    ///
    /// Example:
    /// ```swift
    /// let logging = LoggingInspector(level: .verbose)
    /// session.addInspector(logging)
    ///
    /// let metrics = MetricsInspector()
    /// session.addInspector(metrics)
    /// ```
    public func addInspector(_ inspector: RequestResponseInspector) async {
        await inspectorManager.add(inspector)
    }

    /// Remove an inspector by its identifier
    /// - Parameter identifier: The identifier of the inspector to remove
    public func removeInspector(identifier: String) async {
        await inspectorManager.remove(identifier: identifier)
    }

    /// Remove all inspectors
    public func removeAllInspectors() async {
        await inspectorManager.removeAll()
    }

    /// Get the current list of inspector identifiers
    public func inspectorIdentifiers() async -> [String] {
        await inspectorManager.getIdentifiers()
    }

    // MARK: - Enhanced HTTP Methods

    /// Perform an authenticated request with specified HTTP method
    /// - Parameters:
    ///   - url: The URL to request
    ///   - method: HTTP method (GET, POST, PUT, PATCH, DELETE)
    ///   - headers: Additional headers to include
    ///   - body: Optional request body data
    ///   - retryOn401: Whether to retry after token refresh on 401 response
    /// - Returns: Response data and URLResponse
    public func request(
        _ url: URL,
        method: HTTPMethod = .GET,
        headers: [String: String]? = nil,
        body: Data? = nil,
        retryOn401: Bool = true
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

        return try await data(for: request, retryOn401: retryOn401)
    }

    // MARK: - Convenience Methods

    /// Perform an authenticated GET request
    /// - Parameters:
    ///   - url: The URL to request
    ///   - headers: Additional headers to include
    ///   - retryOn401: Whether to retry after token refresh on 401 response
    /// - Returns: Response data and URLResponse
    public func get(
        _ url: URL,
        headers: [String: String]? = nil,
        retryOn401: Bool = true
    ) async throws -> (Data, URLResponse) {
        try await request(url, method: .GET, headers: headers, retryOn401: retryOn401)
    }

    /// Perform an authenticated POST request
    /// - Parameters:
    ///   - url: The URL to request
    ///   - body: Optional request body data
    ///   - headers: Additional headers to include
    ///   - retryOn401: Whether to retry after token refresh on 401 response
    /// - Returns: Response data and URLResponse
    public func post(
        _ url: URL,
        body: Data? = nil,
        headers: [String: String]? = nil,
        retryOn401: Bool = true
    ) async throws -> (Data, URLResponse) {
        try await request(url, method: .POST, headers: headers, body: body, retryOn401: retryOn401)
    }

    /// Perform an authenticated PUT request
    /// - Parameters:
    ///   - url: The URL to request
    ///   - body: Optional request body data
    ///   - headers: Additional headers to include
    ///   - retryOn401: Whether to retry after token refresh on 401 response
    /// - Returns: Response data and URLResponse
    public func put(
        _ url: URL,
        body: Data? = nil,
        headers: [String: String]? = nil,
        retryOn401: Bool = true
    ) async throws -> (Data, URLResponse) {
        try await request(url, method: .PUT, headers: headers, body: body, retryOn401: retryOn401)
    }

    /// Perform an authenticated PATCH request
    /// - Parameters:
    ///   - url: The URL to request
    ///   - body: Optional request body data
    ///   - headers: Additional headers to include
    ///   - retryOn401: Whether to retry after token refresh on 401 response
    /// - Returns: Response data and URLResponse
    public func patch(
        _ url: URL,
        body: Data? = nil,
        headers: [String: String]? = nil,
        retryOn401: Bool = true
    ) async throws -> (Data, URLResponse) {
        try await request(url, method: .PATCH, headers: headers, body: body, retryOn401: retryOn401)
    }

    /// Perform an authenticated DELETE request
    /// - Parameters:
    ///   - url: The URL to request
    ///   - headers: Additional headers to include
    ///   - retryOn401: Whether to retry after token refresh on 401 response
    /// - Returns: Response data and URLResponse
    public func delete(
        _ url: URL,
        headers: [String: String]? = nil,
        retryOn401: Bool = true
    ) async throws -> (Data, URLResponse) {
        try await request(url, method: .DELETE, headers: headers, retryOn401: retryOn401)
    }

    // MARK: - File Operations

    /// Download a file with authentication
    /// - Parameters:
    ///   - url: The URL to download from
    ///   - retryOn401: Whether to retry after token refresh on 401 response
    /// - Returns: Local file URL and response
    ///
    /// - Note: The downloaded file is stored in a temporary location. Move it to a
    ///   permanent location if you need to keep it after the session ends.
    ///
    /// Example:
    /// ```swift
    /// let (tempURL, response) = try await session.download(from: fileURL)
    /// // Move to permanent location
    /// try FileManager.default.moveItem(at: tempURL, to: destinationURL)
    /// ```
    public func download(
        from url: URL,
        retryOn401: Bool = true
    ) async throws -> (URL, URLResponse) {
        try await authorized(retryOn401: retryOn401, carriesOwnAuthorization: false) { authorizationHeader in
            var request = URLRequest(url: url)
            if let authorizationHeader {
                request.setValue(authorizationHeader, forHTTPHeaderField: "Authorization")
            }
            return try await self.session.compatibleDownload(for: request)
        }
    }

    /// Upload a file from disk with authentication
    /// - Parameters:
    ///   - url: The URL to upload to
    ///   - fileURL: The local file URL to upload
    ///   - method: HTTP method to use (defaults to POST)
    ///   - headers: Additional headers to include
    ///   - retryOn401: Whether to retry after token refresh on 401 response
    /// - Returns: Response data and response
    public func uploadFile(
        to url: URL,
        fromFile fileURL: URL,
        method: HTTPMethod = .POST,
        headers: [String: String]? = nil,
        retryOn401: Bool = true
    ) async throws -> (Data, URLResponse) {
        let fileData = try Data(contentsOf: fileURL)

        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue

        // Apply custom headers
        headers?.forEach { key, value in
            request.setValue(value, forHTTPHeaderField: key)
        }

        return try await upload(for: request, from: fileData, retryOn401: retryOn401)
    }

    /// Upload multipart form data with authentication
    /// - Parameters:
    ///   - url: The URL to upload to
    ///   - multipart: The multipart form data to upload
    ///   - method: HTTP method to use (defaults to POST)
    ///   - retryOn401: Whether to retry after token refresh on 401 response
    /// - Returns: Response data and response
    ///
    /// Example:
    /// ```swift
    /// var multipart = MultipartFormData()
    /// multipart.append("John Doe", name: "username")
    /// multipart.appendFile(imageData, name: "avatar", filename: "profile.jpg", mimeType: "image/jpeg")
    ///
    /// let (data, response) = try await session.uploadMultipart(to: uploadURL, multipart: multipart)
    /// ```
    public func uploadMultipart(
        to url: URL,
        multipart: MultipartFormData,
        method: HTTPMethod = .POST,
        retryOn401: Bool = true
    ) async throws -> (Data, URLResponse) {
        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        request.setValue(multipart.contentType, forHTTPHeaderField: "Content-Type")

        let body = multipart.encode()
        return try await upload(for: request, from: body, retryOn401: retryOn401)
    }
}

#if !os(Linux)
/// Extension to create an AuthenticatedURLSession from AuthManager
@available(iOS 13.0, macOS 10.15, *)
extension AuthManager {
    /// Create an authenticated URLSession that automatically injects the current auth token
    ///
    /// On a 401 the session refreshes only the session the request was sent
    /// for and retries once. The final response is returned whatever its
    /// status, and a repeated 401 never signs the user out. A request that
    /// already has an `Authorization` header is sent unchanged.
    /// - Parameter configuration: The URLSessionConfiguration to use (defaults to .default)
    /// - Returns: An AuthenticatedURLSession instance
    public func createAuthenticatedURLSession(
        configuration: URLSessionConfiguration = .default
    ) -> AuthenticatedURLSession {
        // 401 recovery is scoped to the session each request was sent for: a
        // rejected request can never refresh a session that replaced it.
        AuthenticatedURLSession(
            configuration: configuration,
            scopedSender: ScopedWrapperSender(authority: self, logger: logger)
        )
    }
}
#endif
