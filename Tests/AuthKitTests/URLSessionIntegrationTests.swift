import XCTest
@testable import AuthKit

#if canImport(Combine)
@available(iOS 15.0, macOS 12.0, *)
final class URLSessionIntegrationTests: XCTestCase {
    private var authManager: AuthManager!
    private var mockClient: EnhancedMockNetworkClient!
    private var mockStorage: InMemoryTokenStorage!

    override func setUp() async throws {
        try await super.setUp()
        mockClient = EnhancedMockNetworkClient()
        mockStorage = InMemoryTokenStorage()

        let config = try AuthConfig(
            baseURL: URL(string: "https://api.example.com")!,
            endpoints: .default
        )
        let client = AuthClient(config: config, networkClient: mockClient)
        let token = AuthToken(
            accessToken: "test-access-token",
            refreshToken: "test-refresh-token",
            tokenType: "Bearer"
        )
        try await mockStorage.store(token)
        authManager = await MainActor.run {
            AuthManager(client: client, storage: mockStorage)
        }
        await waitUntilAuthenticated(accessToken: token.accessToken, manager: authManager)
    }

    override func tearDown() async throws {
        authManager = nil
        mockClient = nil
        mockStorage = nil
        try await super.tearDown()
    }

    func testAuthenticatedURLSessionCreation() async throws {
        await MainActor.run {
            let session = authManager.createAuthenticatedURLSession()
            XCTAssertNotNil(session)
            XCTAssertNotNil(session.underlyingSession)
        }
    }

    func testRequestInterceptorCreation() async throws {
        await MainActor.run {
            let interceptor = authManager.createRequestInterceptor()
            XCTAssertNotNil(interceptor)
        }
    }

    func testInterceptedURLSessionCreation() async throws {
        await MainActor.run {
            let session = authManager.createInterceptedURLSession()
            XCTAssertNotNil(session)
            XCTAssertNotNil(session.underlyingSession)
        }
    }

    func testRequestInterceptorAdapt() async throws {
        let interceptor = await MainActor.run {
            authManager.createRequestInterceptor()
        }

        let request = URLRequest(url: URL(string: "https://api.example.com/test")!)
        let adaptedRequest = try await interceptor.adapt(request)

        XCTAssertEqual(
            adaptedRequest.value(forHTTPHeaderField: "Authorization"),
            "Bearer test-access-token"
        )
    }

    func testRequestInterceptorAdaptWithoutToken() async throws {
        // Delete token from storage
        try await mockStorage.delete()

        // Create a fresh AuthManager that will load from empty storage
        let config = try AuthConfig(
            baseURL: URL(string: "https://api.example.com")!,
            endpoints: .default
        )
        let client = AuthClient(config: config, networkClient: mockClient)
        let freshAuthManager = await MainActor.run {
            AuthManager(client: client, storage: mockStorage)
        }

        let interceptor = await MainActor.run {
            freshAuthManager.createRequestInterceptor()
        }

        let request = URLRequest(url: URL(string: "https://api.example.com/test")!)
        let adaptedRequest = try await interceptor.adapt(request)

        // Should not add Authorization header if no token
        XCTAssertNil(adaptedRequest.value(forHTTPHeaderField: "Authorization"))
    }

    // MARK: - Authenticated Configuration Tests

    func testCreateAuthenticatedConfiguration() async throws {
        let config = await MainActor.run {
            authManager.createAuthenticatedConfiguration()
        }

        XCTAssertNotNil(config)
        XCTAssertNotNil(config.protocolClasses)

        // Should contain AdvancedAuthURLProtocol by default (retryOn401 = true)
        let containsAdvancedProtocol = config.protocolClasses?.contains { $0 == AdvancedAuthURLProtocol.self } ?? false
        XCTAssertTrue(containsAdvancedProtocol, "Should contain AdvancedAuthURLProtocol by default")
    }

    func testCreateAuthenticatedConfigurationWithOptions() async throws {
        let options = SessionConfigurationOptions(
            retryOn401: true,
            timeoutInterval: 30,
            additionalHeaders: ["X-Custom-Header": "test-value"]
        )

        let config = await MainActor.run {
            authManager.createAuthenticatedConfiguration(options: options)
        }

        XCTAssertEqual(config.timeoutIntervalForRequest, 30)

        // Check additional headers
        let headers = config.httpAdditionalHeaders as? [String: String]
        XCTAssertEqual(headers?["X-Custom-Header"], "test-value")
    }

    func testCreateAuthenticatedConfigurationWithoutRetry() async throws {
        let options = SessionConfigurationOptions(retryOn401: false)

        let config = await MainActor.run {
            authManager.createAuthenticatedConfiguration(options: options)
        }

        // Should contain AuthURLProtocol (not AdvancedAuthURLProtocol) when retryOn401 = false
        let containsBasicProtocol = config.protocolClasses?.contains { $0 == AuthURLProtocol.self } ?? false
        XCTAssertTrue(containsBasicProtocol, "Should contain AuthURLProtocol when retryOn401 is false")
    }

    func testCreateAuthenticatedConfigurationFromEphemeral() async throws {
        let config = await MainActor.run {
            authManager.createAuthenticatedConfiguration(from: .ephemeral)
        }

        XCTAssertNotNil(config)
        // Ephemeral config should still have our protocol classes
        let containsAdvancedProtocol = config.protocolClasses?.contains { $0 == AdvancedAuthURLProtocol.self } ?? false
        XCTAssertTrue(containsAdvancedProtocol, "Ephemeral config should have auth protocol")
    }

    // MARK: - Inspector Tests

    func testAddAndRemoveInspector() async throws {
        let session = await MainActor.run {
            authManager.createAuthenticatedURLSession()
        }

        let inspector = LoggingInspector(identifier: "test-inspector")
        await session.addInspector(inspector)

        let identifiers = await session.inspectorIdentifiers()
        XCTAssertTrue(identifiers.contains("test-inspector"))

        await session.removeInspector(identifier: "test-inspector")

        let updatedIdentifiers = await session.inspectorIdentifiers()
        XCTAssertFalse(updatedIdentifiers.contains("test-inspector"))
    }

    func testRemoveAllInspectors() async throws {
        let session = await MainActor.run {
            authManager.createAuthenticatedURLSession()
        }

        await session.addInspector(LoggingInspector(identifier: "inspector-1"))
        await session.addInspector(LoggingInspector(identifier: "inspector-2"))
        await session.addInspector(MetricsInspector(identifier: "inspector-3"))

        let identifiers = await session.inspectorIdentifiers()
        XCTAssertEqual(identifiers.count, 3)

        await session.removeAllInspectors()

        let updatedIdentifiers = await session.inspectorIdentifiers()
        XCTAssertEqual(updatedIdentifiers.count, 0)
    }

    func testLoggingInspectorCreation() {
        let inspector = LoggingInspector(level: .verbose)
        XCTAssertEqual(inspector.identifier, "AuthKit.Logging")
        XCTAssertEqual(inspector.level, .verbose)
    }

    func testMetricsInspectorCreation() async {
        let metrics = MetricsInspector()
        XCTAssertEqual(metrics.identifier, "AuthKit.Metrics")
        let currentMetrics = await metrics.metrics
        XCTAssertEqual(currentMetrics.totalRequests, 0)
        XCTAssertEqual(currentMetrics.successRate, 0)
    }

    func testMetricsInspectorReset() async {
        let metrics = MetricsInspector()

        // Manually simulate some metrics
        await metrics.reset()

        let currentMetrics = await metrics.metrics
        XCTAssertEqual(currentMetrics.totalRequests, 0)
        XCTAssertEqual(currentMetrics.successfulRequests, 0)
        XCTAssertEqual(currentMetrics.failedRequests, 0)
    }

    // MARK: - Multipart Form Data Tests

    func testMultipartFormDataBasicEncoding() {
        var multipart = MultipartFormData(boundary: "test-boundary")
        multipart.append("test-value", name: "field")

        let encoded = multipart.encode()
        let string = String(data: encoded, encoding: .utf8)!

        XCTAssertTrue(string.contains("--test-boundary"))
        XCTAssertTrue(string.contains("name=\"field\""))
        XCTAssertTrue(string.contains("test-value"))
        XCTAssertTrue(string.contains("--test-boundary--"))
    }

    func testMultipartFormDataFileEncoding() {
        var multipart = MultipartFormData(boundary: "test-boundary")
        multipart.appendFile(
            Data("file content".utf8),
            name: "file",
            filename: "test.txt",
            mimeType: "text/plain"
        )

        let encoded = multipart.encode()
        let string = String(data: encoded, encoding: .utf8)!

        XCTAssertTrue(string.contains("name=\"file\""))
        XCTAssertTrue(string.contains("filename=\"test.txt\""))
        XCTAssertTrue(string.contains("Content-Type: text/plain"))
        XCTAssertTrue(string.contains("file content"))
    }

    func testMultipartFormDataContentType() {
        let multipart = MultipartFormData(boundary: "my-boundary")
        XCTAssertEqual(multipart.contentType, "multipart/form-data; boundary=my-boundary")
    }

    func testMultipartFormDataCount() {
        var multipart = MultipartFormData()
        XCTAssertTrue(multipart.isEmpty)
        XCTAssertEqual(multipart.count, 0)

        multipart.append("value1", name: "field1")
        multipart.append("value2", name: "field2")

        XCTAssertFalse(multipart.isEmpty)
        XCTAssertEqual(multipart.count, 2)
    }

    func testMultipartFormDataMixedContent() {
        var multipart = MultipartFormData(boundary: "mixed-boundary")

        // Add string field
        multipart.append("John Doe", name: "username")

        // Add file
        multipart.appendFile(
            Data("binary data".utf8),
            name: "avatar",
            filename: "avatar.png",
            mimeType: "image/png"
        )

        // Add raw data
        multipart.append(Data("raw data".utf8), name: "data")

        let encoded = multipart.encode()
        let string = String(data: encoded, encoding: .utf8)!

        XCTAssertEqual(multipart.count, 3)
        XCTAssertTrue(string.contains("John Doe"))
        XCTAssertTrue(string.contains("filename=\"avatar.png\""))
        XCTAssertTrue(string.contains("Content-Type: image/png"))
        XCTAssertTrue(string.contains("raw data"))
    }

    // MARK: - HTTP Method Tests

    func testAuthenticatedURLSessionHasHTTPMethods() async throws {
        let session = await MainActor.run {
            authManager.createAuthenticatedURLSession()
        }

        // Verify the methods exist (compile-time check)
        XCTAssertNotNil(session)

        // We can't easily test actual network calls without a mock server,
        // but we can verify the methods are available
        let url = URL(string: "https://api.example.com/test")!

        // These should compile and be available
        _ = session.get as (URL, [String: String]?, Bool) async throws -> (Data, URLResponse)
        _ = session.post as (URL, Data?, [String: String]?, Bool) async throws -> (Data, URLResponse)
        _ = session.put as (URL, Data?, [String: String]?, Bool) async throws -> (Data, URLResponse)
        _ = session.patch as (URL, Data?, [String: String]?, Bool) async throws -> (Data, URLResponse)
        _ = session.delete as (URL, [String: String]?, Bool) async throws -> (Data, URLResponse)
        _ = session.request as (URL, HTTPMethod, [String: String]?, Data?, Bool) async throws -> (Data, URLResponse)
        _ = session.download as (URL, Bool) async throws -> (URL, URLResponse)
        _ = session.uploadMultipart as (URL, MultipartFormData, HTTPMethod, Bool) async throws -> (Data, URLResponse)
    }

    func testInterceptedURLSessionHasHTTPMethods() async throws {
        let session = await MainActor.run {
            authManager.createInterceptedURLSession()
        }

        XCTAssertNotNil(session)

        // Verify methods are available
        _ = session.get as (URL, [String: String]?) async throws -> (Data, URLResponse)
        _ = session.post as (URL, Data?, [String: String]?) async throws -> (Data, URLResponse)
        _ = session.put as (URL, Data?, [String: String]?) async throws -> (Data, URLResponse)
        _ = session.patch as (URL, Data?, [String: String]?) async throws -> (Data, URLResponse)
        _ = session.delete as (URL, [String: String]?) async throws -> (Data, URLResponse)
        _ = session.request as (URL, HTTPMethod, [String: String]?, Data?) async throws -> (Data, URLResponse)
    }

    private func waitUntilAuthenticated(accessToken: String, manager: AuthManager) async {
        let deadline = Date().addingTimeInterval(5)

        while await manager.currentAccessToken() != accessToken {
            guard Date() < deadline else {
                XCTFail("AuthManager did not load \(accessToken)")
                return
            }
            await Task.yield()
        }
    }
}
#endif
