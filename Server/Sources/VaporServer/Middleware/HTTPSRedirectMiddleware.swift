import Vapor

/// Middleware that enforces HTTPS in production by redirecting HTTP requests
struct HTTPSRedirectMiddleware: AsyncMiddleware {
    let environment: Environment
    let skipRedirect: Bool

    init(environment: Environment = .production) {
        self.environment = environment
        // Allow disabling HTTPS redirect via environment variable
        // Useful for staging environments without SSL configured
        self.skipRedirect = Environment.get("SKIP_HTTPS_REDIRECT")?.lowercased() == "true"
    }

    func respond(to request: Request, chainingTo next: AsyncResponder) async throws -> Response {
        // Only enforce HTTPS in production (and not if explicitly disabled)
        guard environment == .production, !skipRedirect else {
            return try await next.respond(to: request)
        }

        // Check if request is already HTTPS
        // Check both the scheme and X-Forwarded-Proto header (for reverse proxies)
        let isHTTPS = request.url.scheme == "https" ||
                      request.headers.first(name: "X-Forwarded-Proto") == "https" ||
                      request.headers.first(name: "X-Forwarded-SSL") == "on"

        if !isHTTPS {
            // Parse host header which may include port (e.g., "example.com:8080")
            let hostHeader = request.headers.first(name: .host) ?? request.url.host ?? ""
            let hostComponents = hostHeader.split(separator: ":", maxSplits: 1)
            let host = String(hostComponents.first ?? "")
            let port = hostComponents.count > 1 ? Int(hostComponents[1]) : nil

            // Build HTTPS URL
            var components = URLComponents()
            components.scheme = "https"
            components.host = host
            // Only include port if it's non-standard (not 443 for HTTPS)
            if let port = port, port != 443 {
                components.port = port
            }
            components.path = request.url.path
            components.query = request.url.query

            guard let httpsURL = components.url else {
                throw Abort(.internalServerError, reason: "Failed to construct HTTPS URL")
            }

            // Return 301 Permanent Redirect
            return request.redirect(to: httpsURL.absoluteString, redirectType: .permanent)
        }

        let response = try await next.respond(to: request)

        // Add HSTS header to tell browsers to always use HTTPS
        // max-age=31536000 = 1 year
        var secureResponse = response
        secureResponse.headers.add(name: "Strict-Transport-Security", value: "max-age=31536000; includeSubDomains; preload")

        return secureResponse
    }
}
