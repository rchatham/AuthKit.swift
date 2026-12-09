import Vapor

/// Log format options for request logging
enum LogFormat: String {
    case text = "text"
    case json = "json"

    static var current: LogFormat {
        guard let format = Environment.get("LOG_FORMAT")?.lowercased() else {
            return .text
        }
        return LogFormat(rawValue: format) ?? .text
    }
}

/// Middleware that logs all HTTP requests with timing, request IDs, and response status.
///
/// Supports two output formats controlled by `LOG_FORMAT` environment variable:
/// - `text` (default): Human-readable format with request ID prefix
/// - `json`: Machine-parseable JSON format for log aggregation
///
/// JSON log format includes:
/// - `timestamp`: ISO8601 timestamp
/// - `level`: Log level (info, warning, error)
/// - `request_id`: Unique request identifier
/// - `method`: HTTP method
/// - `path`: Request path
/// - `status`: HTTP status code
/// - `duration_ms`: Request duration in milliseconds
/// - `client_ip`: Client IP address
/// - `user_agent`: User agent string (truncated)
/// - `error`: Error message (if applicable)
struct RequestLoggingMiddleware: AsyncMiddleware {
    private let format: LogFormat

    init(format: LogFormat? = nil) {
        self.format = format ?? LogFormat.current
    }

    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        // Generate unique request ID
        let requestId = UUID().uuidString

        // Store request ID for use by other components
        request.storage[RequestIdKey.self] = requestId

        // Record start time
        let startTime = Date()

        // Get client info
        let clientIP = extractClientIP(from: request)
        let userAgent = request.headers.first(name: .userAgent)

        // Log request start (only in text mode to reduce noise)
        if format == .text {
            request.logger.info("[\(requestId)] \(request.method.rawValue) \(request.url.path) from \(clientIP)")
        }

        // Process the request
        let response: Response
        do {
            response = try await next.respond(to: request)
        } catch {
            // Log error
            let duration = Date().timeIntervalSince(startTime)
            logRequest(
                request: request,
                requestId: requestId,
                status: 500,
                duration: duration,
                clientIP: clientIP,
                userAgent: userAgent,
                error: error
            )
            throw error
        }

        // Calculate duration
        let duration = Date().timeIntervalSince(startTime)

        // Add request ID to response headers
        response.headers.add(name: "X-Request-ID", value: requestId)

        // Log completed request
        logRequest(
            request: request,
            requestId: requestId,
            status: Int(response.status.code),
            duration: duration,
            clientIP: clientIP,
            userAgent: userAgent,
            error: nil
        )

        // Record metrics
        let endpoint = normalizeEndpoint(request.url.path)
        await request.metrics.recordRequest(
            endpoint: endpoint,
            status: Int(response.status.code),
            durationSeconds: duration
        )

        return response
    }

    /// Normalize endpoint for metrics aggregation (remove IDs)
    private func normalizeEndpoint(_ path: String) -> String {
        // Replace UUIDs with :id placeholder
        let uuidPattern = "[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}"
        var normalized = path

        if let regex = try? NSRegularExpression(pattern: uuidPattern, options: []) {
            normalized = regex.stringByReplacingMatches(
                in: normalized,
                options: [],
                range: NSRange(normalized.startIndex..., in: normalized),
                withTemplate: ":id"
            )
        }

        // Replace numeric IDs with :id placeholder
        let numericPattern = "/[0-9]+(?=/|$)"
        if let regex = try? NSRegularExpression(pattern: numericPattern, options: []) {
            normalized = regex.stringByReplacingMatches(
                in: normalized,
                options: [],
                range: NSRange(normalized.startIndex..., in: normalized),
                withTemplate: "/:id"
            )
        }

        return normalized
    }

    private func logRequest(
        request: Request,
        requestId: String,
        status: Int,
        duration: TimeInterval,
        clientIP: String,
        userAgent: String?,
        error: Error?
    ) {
        switch format {
        case .text:
            logTextFormat(
                request: request,
                requestId: requestId,
                status: status,
                duration: duration,
                error: error
            )
        case .json:
            logJSONFormat(
                request: request,
                requestId: requestId,
                status: status,
                duration: duration,
                clientIP: clientIP,
                userAgent: userAgent,
                error: error
            )
        }
    }

    private func logTextFormat(
        request: Request,
        requestId: String,
        status: Int,
        duration: TimeInterval,
        error: Error?
    ) {
        let logMessage: String
        if let error = error {
            logMessage = "[\(requestId)] \(request.method.rawValue) \(request.url.path) - ERROR (\(formatDuration(duration))): \(error)"
        } else {
            logMessage = "[\(requestId)] \(request.method.rawValue) \(request.url.path) - \(status) (\(formatDuration(duration)))"
        }

        switch status {
        case 200..<300:
            request.logger.info("\(logMessage)")
        case 300..<400:
            request.logger.notice("\(logMessage)")
        case 400..<500:
            request.logger.warning("\(logMessage)")
        case 500...:
            request.logger.error("\(logMessage)")
        default:
            request.logger.info("\(logMessage)")
        }
    }

    private func logJSONFormat(
        request: Request,
        requestId: String,
        status: Int,
        duration: TimeInterval,
        clientIP: String,
        userAgent: String?,
        error: Error?
    ) {
        var logData: [String: Any] = [
            "timestamp": ISO8601DateFormatter().string(from: Date()),
            "request_id": requestId,
            "method": request.method.rawValue,
            "path": request.url.path,
            "status": status,
            "duration_ms": Int(duration * 1000),
            "client_ip": clientIP
        ]

        // Add optional fields
        if let userAgent = userAgent {
            // Truncate long user agents
            logData["user_agent"] = String(userAgent.prefix(200))
        }

        if let query = request.url.query, !query.isEmpty {
            logData["query"] = query
        }

        // Add error info if present
        if let error = error {
            logData["error"] = String(describing: error)
        }

        // Determine log level
        let level: String
        switch status {
        case 200..<300: level = "info"
        case 300..<400: level = "info"
        case 400..<500: level = "warn"
        case 500...: level = "error"
        default: level = "info"
        }
        logData["level"] = level

        // Convert to JSON string
        if let jsonData = try? JSONSerialization.data(withJSONObject: logData, options: []),
           let jsonString = String(data: jsonData, encoding: .utf8) {
            // Print directly to stdout for log aggregation
            print(jsonString)
        }
    }

    private func extractClientIP(from request: Request) -> String {
        // Check X-Forwarded-For first (may contain multiple IPs)
        if let forwardedFor = request.headers.first(name: "X-Forwarded-For") {
            // Take the first IP (original client)
            return forwardedFor.split(separator: ",").first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? forwardedFor
        }

        // Check X-Real-IP
        if let realIP = request.headers.first(name: "X-Real-IP") {
            return realIP
        }

        // Fall back to direct connection
        return request.remoteAddress?.ipAddress ?? "unknown"
    }

    private func formatDuration(_ duration: TimeInterval) -> String {
        if duration < 1 {
            return String(format: "%.0fms", duration * 1000)
        } else {
            return String(format: "%.2fs", duration)
        }
    }
}

// MARK: - Request ID Storage Key

struct RequestIdKey: StorageKey {
    typealias Value = String
}

extension Request {
    /// The unique request ID for this request
    var requestId: String {
        storage[RequestIdKey.self] ?? "unknown"
    }
}
