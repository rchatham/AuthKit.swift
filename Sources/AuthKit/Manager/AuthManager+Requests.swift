import Foundation

// MARK: - Convenience Request Methods

@available(iOS 13.0, macOS 10.15, *)
extension AuthManager {

    // MARK: - GET Requests

    /// Make an authenticated GET request with automatic JSON decoding
    ///
    /// Example:
    /// ```swift
    /// struct User: Codable {
    ///     let id: Int
    ///     let name: String
    /// }
    ///
    /// let user: User = try await authManager.get("/api/users/123")
    /// ```
    ///
    /// - Parameters:
    ///   - url: The full URL or endpoint path to request
    ///   - headers: Optional additional headers to include
    /// - Returns: Decoded response of type T
    /// - Throws: `AuthError.noToken` if not authenticated, network or decoding errors
    @MainActor
    public func get<T: Decodable>(
        _ url: URL,
        headers: [String: String]? = nil
    ) async throws -> T {
        let request = try buildAuthenticatedRequest(url: url, method: "GET", headers: headers, body: nil)
        return try await performRequest(request)
    }

    /// Make an authenticated GET request that returns raw Data
    ///
    /// - Parameters:
    ///   - url: The full URL to request
    ///   - headers: Optional additional headers to include
    /// - Returns: Raw response data and HTTP response
    @MainActor
    public func getData(
        _ url: URL,
        headers: [String: String]? = nil
    ) async throws -> (Data, HTTPURLResponse) {
        let request = try buildAuthenticatedRequest(url: url, method: "GET", headers: headers, body: nil)
        return try await performRawRequest(request)
    }

    // MARK: - POST Requests

    /// Make an authenticated POST request with JSON body and automatic decoding
    ///
    /// Example:
    /// ```swift
    /// struct CreateUserRequest: Codable {
    ///     let name: String
    ///     let email: String
    /// }
    ///
    /// struct User: Codable {
    ///     let id: Int
    ///     let name: String
    /// }
    ///
    /// let newUser = CreateUserRequest(name: "John", email: "john@example.com")
    /// let created: User = try await authManager.post("/api/users", body: newUser)
    /// ```
    ///
    /// - Parameters:
    ///   - url: The full URL to request
    ///   - body: The request body to encode as JSON
    ///   - headers: Optional additional headers to include
    /// - Returns: Decoded response of type U
    @MainActor
    public func post<T: Encodable, U: Decodable>(
        _ url: URL,
        body: T,
        headers: [String: String]? = nil
    ) async throws -> U {
        let bodyData = try JSONEncoder().encode(body)
        let request = try buildAuthenticatedRequest(url: url, method: "POST", headers: headers, body: bodyData)
        return try await performRequest(request)
    }

    /// Make an authenticated POST request without a response body
    ///
    /// - Parameters:
    ///   - url: The full URL to request
    ///   - body: The request body to encode as JSON
    ///   - headers: Optional additional headers to include
    @MainActor
    public func post<T: Encodable>(
        _ url: URL,
        body: T,
        headers: [String: String]? = nil
    ) async throws {
        let bodyData = try JSONEncoder().encode(body)
        let request = try buildAuthenticatedRequest(url: url, method: "POST", headers: headers, body: bodyData)
        let _: EmptyDecodable = try await performRequest(request)
    }

    /// Make an authenticated POST request with raw Data body
    ///
    /// - Parameters:
    ///   - url: The full URL to request
    ///   - data: The raw data to send
    ///   - headers: Optional additional headers to include
    /// - Returns: Decoded response of type T
    @MainActor
    public func post<T: Decodable>(
        _ url: URL,
        data: Data,
        headers: [String: String]? = nil
    ) async throws -> T {
        let request = try buildAuthenticatedRequest(url: url, method: "POST", headers: headers, body: data)
        return try await performRequest(request)
    }

    // MARK: - PUT Requests

    /// Make an authenticated PUT request with JSON body and automatic decoding
    ///
    /// - Parameters:
    ///   - url: The full URL to request
    ///   - body: The request body to encode as JSON
    ///   - headers: Optional additional headers to include
    /// - Returns: Decoded response of type U
    @MainActor
    public func put<T: Encodable, U: Decodable>(
        _ url: URL,
        body: T,
        headers: [String: String]? = nil
    ) async throws -> U {
        let bodyData = try JSONEncoder().encode(body)
        let request = try buildAuthenticatedRequest(url: url, method: "PUT", headers: headers, body: bodyData)
        return try await performRequest(request)
    }

    /// Make an authenticated PUT request without a response body
    ///
    /// - Parameters:
    ///   - url: The full URL to request
    ///   - body: The request body to encode as JSON
    ///   - headers: Optional additional headers to include
    @MainActor
    public func put<T: Encodable>(
        _ url: URL,
        body: T,
        headers: [String: String]? = nil
    ) async throws {
        let bodyData = try JSONEncoder().encode(body)
        let request = try buildAuthenticatedRequest(url: url, method: "PUT", headers: headers, body: bodyData)
        let _: EmptyDecodable = try await performRequest(request)
    }

    // MARK: - PATCH Requests

    /// Make an authenticated PATCH request with JSON body and automatic decoding
    ///
    /// - Parameters:
    ///   - url: The full URL to request
    ///   - body: The request body to encode as JSON
    ///   - headers: Optional additional headers to include
    /// - Returns: Decoded response of type U
    @MainActor
    public func patch<T: Encodable, U: Decodable>(
        _ url: URL,
        body: T,
        headers: [String: String]? = nil
    ) async throws -> U {
        let bodyData = try JSONEncoder().encode(body)
        let request = try buildAuthenticatedRequest(url: url, method: "PATCH", headers: headers, body: bodyData)
        return try await performRequest(request)
    }

    /// Make an authenticated PATCH request without a response body
    ///
    /// - Parameters:
    ///   - url: The full URL to request
    ///   - body: The request body to encode as JSON
    ///   - headers: Optional additional headers to include
    @MainActor
    public func patch<T: Encodable>(
        _ url: URL,
        body: T,
        headers: [String: String]? = nil
    ) async throws {
        let bodyData = try JSONEncoder().encode(body)
        let request = try buildAuthenticatedRequest(url: url, method: "PATCH", headers: headers, body: bodyData)
        let _: EmptyDecodable = try await performRequest(request)
    }

    // MARK: - DELETE Requests

    /// Make an authenticated DELETE request
    ///
    /// Example:
    /// ```swift
    /// try await authManager.delete(URL(string: "https://api.example.com/users/123")!)
    /// ```
    ///
    /// - Parameters:
    ///   - url: The full URL to request
    ///   - headers: Optional additional headers to include
    @MainActor
    public func delete(
        _ url: URL,
        headers: [String: String]? = nil
    ) async throws {
        let request = try buildAuthenticatedRequest(url: url, method: "DELETE", headers: headers, body: nil)
        let _: EmptyDecodable = try await performRequest(request)
    }

    /// Make an authenticated DELETE request with a response body
    ///
    /// - Parameters:
    ///   - url: The full URL to request
    ///   - headers: Optional additional headers to include
    /// - Returns: Decoded response of type T
    @MainActor
    public func delete<T: Decodable>(
        _ url: URL,
        headers: [String: String]? = nil
    ) async throws -> T {
        let request = try buildAuthenticatedRequest(url: url, method: "DELETE", headers: headers, body: nil)
        return try await performRequest(request)
    }

    // MARK: - Generic Request

    /// Make an authenticated request with any HTTP method
    ///
    /// This is useful for custom HTTP methods or when you need more control
    /// over the request.
    ///
    /// - Parameters:
    ///   - url: The full URL to request
    ///   - method: The HTTP method to use
    ///   - headers: Optional additional headers to include
    ///   - body: Optional request body
    /// - Returns: Decoded response of type T
    @MainActor
    public func request<T: Decodable>(
        _ url: URL,
        method: String,
        headers: [String: String]? = nil,
        body: Data? = nil
    ) async throws -> T {
        let request = try buildAuthenticatedRequest(url: url, method: method, headers: headers, body: body)
        return try await performRequest(request)
    }

    // MARK: - Private Helpers

    private struct RequestEnvelope {
        let request: URLRequest
        let credential: AuthCredentialSnapshot
    }

    @MainActor
    private func buildAuthenticatedRequest(
        url: URL,
        method: String,
        headers: [String: String]?,
        body: Data?
    ) throws -> RequestEnvelope {
        guard let credential = credentialSnapshot() else {
            throw AuthError.noToken
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body

        // Set content type for requests with body
        if body != nil {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        // Set accept header
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        // Add custom headers. The authorizer adds the session's Authorization
        // header at dispatch; a caller-supplied one is sent as written instead
        // and makes the request ineligible for refresh, retry and logout.
        if let headers = headers {
            for (key, value) in headers {
                request.setValue(value, forHTTPHeaderField: key)
            }
        }

        return RequestEnvelope(request: request, credential: credential)
    }

    @MainActor
    private func performRequest<T: Decodable>(_ request: RequestEnvelope) async throws -> T {
        let (data, _) = try await performRawRequest(request)

        // Handle empty response for void returns
        if T.self == EmptyDecodable.self {
            return EmptyDecodable() as! T
        }

        // Decode response
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(T.self, from: data)
        } catch {
            throw AuthError.decodingError(error)
        }
    }

    @MainActor
    private func performRawRequest(_ envelope: RequestEnvelope) async throws -> (Data, HTTPURLResponse) {
        let requestTransport = requestTransport
        var attempts = 0
        let authorizer = SessionScopedAuthorizer(authority: self, logger: logger)

        // The authorizer owns the 401 policy: it refreshes only the session this
        // request was built for, retries once, and ends that session on a final
        // rejection. See SessionScopedAuthorizer for the full rules.
        let (data, httpResponse) = try await authorizer.perform(
            envelope.request,
            startingWith: envelope.credential,
            replayGuard: AuthRequestReplayGuard()
        ) { request in
            attempts += 1
            return try await requestTransport(request)
        }

        // Preserve the legacy single-retry status contract: the retry's response
        // is returned without a second status classification.
        guard attempts == 1 else { return (data, httpResponse) }

        switch httpResponse.statusCode {
        case 200...299:
            return (data, httpResponse)
        case 400...499:
            let errorMessage = String(data: data, encoding: .utf8)
            throw AuthError.serverError(httpResponse.statusCode, errorMessage)
        case 500...599:
            let errorMessage = String(data: data, encoding: .utf8)
            throw AuthError.serverError(httpResponse.statusCode, errorMessage)
        default:
            throw AuthError.invalidResponse
        }
    }
}

// MARK: - Helper Types

/// Empty response type for requests that don't return a body
private struct EmptyDecodable: Decodable {}
