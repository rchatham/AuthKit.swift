import Vapor

struct SecurityHeadersMiddleware: AsyncMiddleware {
    func respond(to request: Request, chainingTo next: AsyncResponder) async throws -> Response {
        let response = try await next.respond(to: request)
        
        // Add security headers
        response.headers.replaceOrAdd(name: .xContentTypeOptions, value: "nosniff")
        response.headers.replaceOrAdd(name: .xFrameOptions, value: "DENY")
        response.headers.replaceOrAdd(name: "X-XSS-Protection", value: "1; mode=block")
        response.headers.replaceOrAdd(name: "Referrer-Policy", value: "strict-origin-when-cross-origin")
        response.headers.replaceOrAdd(name: "Permissions-Policy", value: "geolocation=(), microphone=(), camera=()")
        
        // Add Strict-Transport-Security for HTTPS connections
        if request.application.environment == .production {
            response.headers.replaceOrAdd(
                name: .strictTransportSecurity,
                value: "max-age=31536000; includeSubDomains; preload"
            )
        }
        
        // Remove server header for security
        response.headers.remove(name: .server)
        
        return response
    }
}

// MARK: - Admin Middleware

struct AdminMiddleware: AsyncMiddleware {
    func respond(to request: Request, chainingTo next: AsyncResponder) async throws -> Response {
        // Ensure user is authenticated
        guard let user = request.auth.get(User.self) else {
            throw Abort(.unauthorized, reason: "Authentication required")
        }
        
        // Ensure user is admin
        guard user.isAdmin else {
            throw Abort(.forbidden, reason: "Admin access required")
        }
        
        return try await next.respond(to: request)
    }
}

// MARK: - Email Verification Middleware

struct EmailVerificationMiddleware: AsyncMiddleware {
    func respond(to request: Request, chainingTo next: AsyncResponder) async throws -> Response {
        // Ensure user is authenticated
        guard let user = request.auth.get(User.self) else {
            throw Abort(.unauthorized, reason: "Authentication required")
        }
        
        // Ensure email is verified
        guard user.isEmailVerified else {
            throw Abort(.forbidden, reason: "Email verification required")
        }
        
        return try await next.respond(to: request)
    }
}