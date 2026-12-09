import Foundation

/// Protocol for logging network requests and responses
public protocol NetworkLogger {
    func logRequest(_ request: URLRequest)
    func logResponse(_ response: URLResponse, data: Data?, error: Error?)
}

/// Debug logger that records redacted network activity in debug builds.
///
/// Sensitive headers, sensitive JSON body fields and sensitive query values are
/// replaced through ``AuthLogRedactor`` before anything is logged, and bodies
/// that are not JSON are reported by size only. Release builds log nothing.
public class DebugNetworkLogger: NetworkLogger {
    private let logger: any AuthLogger

    /// Creates a logger that writes to `logger`.
    public init(logger: any AuthLogger = SystemAuthLogger()) {
        self.logger = logger
    }

    public func logRequest(_ request: URLRequest) {
        #if DEBUG
            var lines = ["\(request.httpMethod ?? "GET") \(AuthLogRedactor.url(request.url))"]

            if let headers = request.allHTTPHeaderFields, !headers.isEmpty {
                for (key, value) in AuthLogRedactor.headers(headers).sorted(by: { $0.key < $1.key }) {
                    lines.append("  \(key): \(value)")
                }
            }

            if let body = request.httpBody, !body.isEmpty {
                lines.append("  Body: \(AuthLogRedactor.body(body))")
            }

            logger.log(.debug, category: "network", message: lines.joined(separator: "\n"))
        #endif
    }

    public func logResponse(_ response: URLResponse, data: Data?, error: Error?) {
        #if DEBUG
            var lines: [String] = []
            var level = AuthLogLevel.debug

            if let httpResponse = response as? HTTPURLResponse {
                lines.append("\(httpResponse.statusCode) \(AuthLogRedactor.url(httpResponse.url))")
                if httpResponse.statusCode >= 400 { level = .error }
            }

            if let error = error {
                lines.append("  Error: \(String(reflecting: type(of: error)))")
                level = .error
            }

            if let data = data, !data.isEmpty {
                lines.append("  Response: \(AuthLogRedactor.body(data))")
            }

            guard !lines.isEmpty else { return }
            logger.log(level, category: "network", message: lines.joined(separator: "\n"))
        #endif
    }
}

/// Silent logger that does nothing (default for release builds)
public class SilentNetworkLogger: NetworkLogger {

    public init() {}

    public func logRequest(_ request: URLRequest) {
        // No-op
    }

    public func logResponse(_ response: URLResponse, data: Data?, error: Error?) {
        // No-op
    }
}

