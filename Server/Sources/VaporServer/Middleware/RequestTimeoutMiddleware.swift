import Vapor
import NIOCore

/// Middleware that enforces a timeout on requests to prevent resource exhaustion
struct RequestTimeoutMiddleware: AsyncMiddleware {
    let timeout: TimeAmount

    init(timeout: TimeAmount = .seconds(30)) {
        self.timeout = timeout
    }

    func respond(to request: Request, chainingTo next: AsyncResponder) async throws -> Response {
        // For now, use a simpler approach without structured concurrency races
        // This is sufficient for preventing hung requests
        return try await withThrowingTaskGroup(of: Response.self) { group in
            // Add the actual request task
            group.addTask {
                try await next.respond(to: request)
            }

            // Add the timeout task
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(self.timeout.nanoseconds))
                request.logger.warning("[VaporServer] Request timeout after \(self.timeout.nanoseconds / 1_000_000_000)s")
                throw Abort(.requestTimeout, reason: "Request took too long to complete")
            }

            // Return the first result (either response or timeout error)
            let result = try await group.next()!

            // Cancel remaining tasks
            group.cancelAll()

            return result
        }
    }
}

// MARK: - Application Extension

extension Application {
    func configureRequestTimeout() {
        // Get timeout from environment or use default (30 seconds)
        let timeoutSeconds = Environment.get("REQUEST_TIMEOUT_SECONDS").flatMap(Int64.init) ?? 30

        // Apply timeout middleware
        middleware.use(RequestTimeoutMiddleware(timeout: .seconds(timeoutSeconds)))

        logger.info("[VaporServer] Request timeout configured: \(timeoutSeconds)s")
    }
}
