import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Protocol for inspecting requests before they are sent
///
/// Implement this protocol to observe, modify, or cancel outgoing requests.
///
/// Example:
/// ```swift
/// class CustomInspector: RequestInspecting {
///     func willSend(_ request: URLRequest) async -> URLRequest? {
///         // Add custom header
///         var modified = request
///         modified.setValue("custom-value", forHTTPHeaderField: "X-Custom")
///         return modified
///     }
/// }
/// ```
public protocol RequestInspecting: Sendable {
    /// Called before a request is sent
    /// - Parameter request: The request about to be sent
    /// - Returns: Modified request, or nil to cancel the request
    func willSend(_ request: URLRequest) async -> URLRequest?
}

/// Protocol for inspecting responses after they are received
///
/// Implement this protocol to observe responses for logging, analytics, or debugging.
///
/// Example:
/// ```swift
/// class ResponseLogger: ResponseInspecting {
///     func didReceive(response: HTTPURLResponse, data: Data, for request: URLRequest, duration: TimeInterval) async {
///         print("[\(response.statusCode)] \(request.url?.absoluteString ?? "") took \(duration)s")
///     }
/// }
/// ```
public protocol ResponseInspecting: Sendable {
    /// Called after a response is received
    /// - Parameters:
    ///   - response: The HTTP response received
    ///   - data: The response body data
    ///   - request: The original request
    ///   - duration: Time taken for the request in seconds
    func didReceive(
        response: HTTPURLResponse,
        data: Data,
        for request: URLRequest,
        duration: TimeInterval
    ) async
}

/// Combined protocol for inspecting both requests and responses
///
/// Implement this protocol when you need to observe the full request/response cycle.
/// The `identifier` property is used to remove inspectors by ID.
///
/// Example:
/// ```swift
/// class NetworkLogger: RequestResponseInspector {
///     let identifier = "com.myapp.network-logger"
///
///     func willSend(_ request: URLRequest) async -> URLRequest? {
///         print("→ \(request.httpMethod ?? "GET") \(request.url?.absoluteString ?? "")")
///         return request
///     }
///
///     func didReceive(response: HTTPURLResponse, data: Data, for request: URLRequest, duration: TimeInterval) async {
///         print("← \(response.statusCode) (\(String(format: "%.2f", duration))s)")
///     }
/// }
/// ```
public protocol RequestResponseInspector: RequestInspecting, ResponseInspecting, Sendable {
    /// Unique identifier for this inspector (used for removal)
    var identifier: String { get }
}

// MARK: - Default Implementations

/// Default implementation that passes requests through unchanged
public extension RequestInspecting {
    func willSend(_ request: URLRequest) async -> URLRequest? {
        return request
    }
}

/// Default implementation that does nothing with responses
public extension ResponseInspecting {
    func didReceive(
        response: HTTPURLResponse,
        data: Data,
        for request: URLRequest,
        duration: TimeInterval
    ) async {
        // No-op by default
    }
}
