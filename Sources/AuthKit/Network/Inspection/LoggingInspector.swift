import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// An inspector that logs network requests and responses
///
/// Add this inspector to your authenticated session for debugging and monitoring:
///
/// ```swift
/// let session = authManager.createAuthenticatedURLSession()
/// session.addInspector(LoggingInspector(level: .verbose))
///
/// // Now all requests will be logged:
/// // [AuthKit] → GET https://api.example.com/users
/// //   Headers: ["Accept": "application/json"]
/// // [AuthKit] ← 200 (0.15s)
/// //   Body: {"users": [...]}
/// ```
@available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
public final class LoggingInspector: RequestResponseInspector, @unchecked Sendable {
    /// Unique identifier for this inspector
    public nonisolated let identifier: String

    /// The detail level for logging
    public let level: LogLevel

    /// Receives each redacted log entry
    private let logger: @Sendable (String) -> Void

    /// Log detail levels
    public enum LogLevel: Sendable {
        /// URL and status code only
        case minimal

        /// URL, status, and headers (default)
        case standard

        /// URL, status, headers, and body preview
        case verbose
    }

    /// Create a new logging inspector
    /// - Parameters:
    ///   - identifier: Unique identifier (defaults to "AuthKit.Logging")
    ///   - level: Detail level for logging (defaults to .standard)
    ///   - logger: Receives each log entry. Entries are redacted through
    ///     ``AuthLogRedactor`` first. Defaults to ``SystemAuthLogger``.
    public init(
        identifier: String = "AuthKit.Logging",
        level: LogLevel = .standard,
        logger: @escaping @Sendable (String) -> Void = {
            SystemAuthLogger().log(.debug, category: "inspector", message: $0)
        }
    ) {
        self.identifier = identifier
        self.level = level
        self.logger = logger
    }

    public func willSend(_ request: URLRequest) async -> URLRequest? {
        var log = "[AuthKit] → \(request.httpMethod ?? "GET") \(AuthLogRedactor.url(request.url))"

        if level != .minimal, let headers = request.allHTTPHeaderFields, !headers.isEmpty {
            log += "\n  Headers: \(formatHeaders(AuthLogRedactor.headers(headers)))"
        }

        if level == .verbose, let body = request.httpBody {
            log += "\n  Body: \(AuthLogRedactor.body(body))"
        }

        logger(log)
        return request
    }

    public func didReceive(
        response: HTTPURLResponse,
        data: Data,
        for request: URLRequest,
        duration: TimeInterval
    ) async {
        let statusEmoji = (200...299).contains(response.statusCode) ? "✓" : "✗"
        var log = "[AuthKit] ← \(statusEmoji) \(response.statusCode) (\(String(format: "%.2fs", duration)))"

        if level == .verbose {
            log += "\n  Body: \(AuthLogRedactor.body(data))"
        }

        logger(log)
    }

    // MARK: - Private Helpers

    private func formatHeaders(_ headers: [String: String]) -> String {
        let pairs = headers.sorted { $0.key < $1.key }.map { "\"\($0.key)\": \"\($0.value)\"" }
        return "[\(pairs.joined(separator: ", "))]"
    }
}
