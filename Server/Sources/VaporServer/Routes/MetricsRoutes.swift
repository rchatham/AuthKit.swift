import Vapor

/// Registers the Prometheus metrics endpoint.
///
/// Endpoint:
/// - `GET /metrics` - Prometheus-compatible metrics in text format
///
/// Security:
/// - In production, this endpoint is protected by IP allowlist or admin auth
/// - In development, it's publicly accessible
func registerMetricsRoutes(_ app: Application) throws {
    // Check if metrics are enabled (default: true)
    let metricsEnabled = Environment.get("ENABLE_METRICS") != "false"

    guard metricsEnabled else {
        app.logger.info("[VaporServer] Metrics endpoint disabled (ENABLE_METRICS=false)")
        return
    }

    // In production, protect the metrics endpoint
    let metricsRoutes: RoutesBuilder
    if app.environment == .production {
        // Check for IP allowlist or require admin auth
        let allowedIPs = Environment.get("METRICS_ALLOWED_IPS")?
            .split(separator: ",")
            .map { String($0).trimmingCharacters(in: .whitespaces) } ?? []

        if allowedIPs.isEmpty {
            // No IP allowlist, require admin authentication
            metricsRoutes = app.grouped(JWTBearerAuthenticator())
                .grouped(User.guardMiddleware())
                .grouped(AdminMiddleware())
            app.logger.warning("[VaporServer] /metrics requires admin auth (set METRICS_ALLOWED_IPS for IP-based access)")
        } else {
            // Use IP-based access control
            metricsRoutes = app.grouped(IPAllowlistMiddleware(allowedIPs: allowedIPs))
            app.logger.info("[VaporServer] /metrics restricted to IPs: \(allowedIPs.joined(separator: ", "))")
        }
    } else {
        metricsRoutes = app
    }

    metricsRoutes.get("metrics") { req async throws -> Response in
        let metrics = await req.metrics.exportPrometheusMetrics()

        var headers = HTTPHeaders()
        headers.contentType = HTTPMediaType(type: "text", subType: "plain", parameters: ["charset": "utf-8"])
        headers.add(name: "Content-Type", value: "text/plain; version=0.0.4")

        return Response(
            status: .ok,
            headers: headers,
            body: .init(string: metrics)
        )
    }

    app.logger.info("[VaporServer] Prometheus metrics endpoint enabled at /metrics")
}

// MARK: - IP Allowlist Middleware

/// Middleware that restricts access to specific IP addresses or CIDR ranges.
struct IPAllowlistMiddleware: AsyncMiddleware {
    let allowedIPs: [String]

    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        let clientIP = extractClientIP(from: request)

        // Check if client IP is in allowlist
        if isAllowed(clientIP) {
            return try await next.respond(to: request)
        }

        // Also check if localhost is always allowed
        if clientIP == "127.0.0.1" || clientIP == "::1" {
            return try await next.respond(to: request)
        }

        throw Abort(.forbidden, reason: "Access denied")
    }

    private func extractClientIP(from request: Request) -> String {
        if let forwardedFor = request.headers.first(name: "X-Forwarded-For") {
            return forwardedFor.split(separator: ",").first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? forwardedFor
        }
        if let realIP = request.headers.first(name: "X-Real-IP") {
            return realIP
        }
        return request.remoteAddress?.ipAddress ?? "unknown"
    }

    private func isAllowed(_ ip: String) -> Bool {
        for allowed in allowedIPs {
            if allowed.contains("/") {
                // CIDR notation - simplified check
                if matchesCIDR(ip: ip, cidr: allowed) {
                    return true
                }
            } else if allowed == ip {
                return true
            }
        }
        return false
    }

    private func matchesCIDR(ip: String, cidr: String) -> Bool {
        // Simplified CIDR matching for common cases
        let parts = cidr.split(separator: "/")
        guard parts.count == 2,
              let prefix = parts.first,
              let maskBits = Int(parts[1]) else {
            return false
        }

        // For /8, /16, /24 networks, do simple prefix matching
        let prefixString = String(prefix)
        let prefixParts = prefixString.split(separator: ".")
        let ipParts = ip.split(separator: ".")

        guard ipParts.count == 4, prefixParts.count == 4 else {
            return false
        }

        let octetsToMatch: Int
        switch maskBits {
        case 8: octetsToMatch = 1
        case 16: octetsToMatch = 2
        case 24: octetsToMatch = 3
        case 32: octetsToMatch = 4
        default: return false // Only support common CIDR masks
        }

        for i in 0..<octetsToMatch {
            if ipParts[i] != prefixParts[i] {
                return false
            }
        }

        return true
    }
}
