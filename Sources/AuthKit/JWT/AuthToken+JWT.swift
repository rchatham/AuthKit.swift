import Foundation

// MARK: - AuthToken JWT Extension

extension AuthToken {

    /// Parse the access token as a JWT and return its components
    /// - Returns: JWTComponents containing header, payload, and signature
    /// - Throws: JWTParseError if the token is not a valid JWT
    ///
    /// Example:
    /// ```swift
    /// let components = try token.parseJWT()
    /// print(components.subject)  // User ID
    /// print(components.expirationDate)  // Expiry
    /// ```
    public func parseJWT() throws -> JWTComponents {
        return try JWTParser.parse(accessToken)
    }

    /// Parse the access token and return all claims as a dictionary
    /// - Returns: Dictionary of claims from the JWT payload
    /// - Throws: JWTParseError if the token is not a valid JWT
    public func parseJWTClaims() throws -> [String: Any] {
        return try parseJWT().payload
    }

    /// Get a specific claim value from the JWT
    /// - Parameters:
    ///   - key: The claim key
    ///   - type: The expected type
    /// - Returns: The claim value, or nil if not present or token is not a JWT
    public func getJWTClaim<T>(_ key: String, as type: T.Type = T.self) -> T? {
        guard let components = try? parseJWT() else { return nil }
        return components.claim(key, as: type)
    }

    /// Check if the token appears to be a JWT (has three dot-separated parts)
    public var isJWT: Bool {
        return accessToken.split(separator: ".").count == 3
    }

    // MARK: - Common JWT Claims

    /// The subject claim ("sub") from the JWT, typically the user ID
    /// Returns nil if token is not a JWT or claim is not present
    public var jwtSubject: String? {
        return getJWTClaim("sub", as: String.self)
    }

    /// The issuer claim ("iss") from the JWT
    /// Returns nil if token is not a JWT or claim is not present
    public var jwtIssuer: String? {
        return getJWTClaim("iss", as: String.self)
    }

    /// The expiration time ("exp") from the JWT as a Date
    /// Returns nil if token is not a JWT or claim is not present
    public var jwtExpirationDate: Date? {
        guard let components = try? parseJWT() else { return nil }
        return components.expirationDate
    }

    /// The issued at time ("iat") from the JWT as a Date
    /// Returns nil if token is not a JWT or claim is not present
    public var jwtIssuedAtDate: Date? {
        guard let components = try? parseJWT() else { return nil }
        return components.issuedAtDate
    }

    /// The JWT ID ("jti") claim
    /// Returns nil if token is not a JWT or claim is not present
    public var jwtId: String? {
        return getJWTClaim("jti", as: String.self)
    }

    /// The audience claim ("aud") from the JWT
    /// Returns nil if token is not a JWT or claim is not present
    public var jwtAudience: [String]? {
        guard let components = try? parseJWT() else { return nil }
        return components.audience
    }

    /// The algorithm used to sign the JWT (from header)
    /// Returns nil if token is not a JWT or header doesn't contain "alg"
    public var jwtAlgorithm: String? {
        guard let components = try? parseJWT() else { return nil }
        return components.algorithm
    }

    // MARK: - JWT Expiration Checks

    /// Check if the JWT is expired based on its "exp" claim
    /// - Parameter buffer: Safety buffer in seconds before actual expiry (default: 30s)
    /// - Returns: true if JWT is expired or expires within buffer, false if no exp claim or not a JWT
    ///
    /// This uses the JWT's "exp" claim rather than the AuthToken's createdAt/expiresIn.
    /// Use this when you need to check expiration based on the actual JWT contents.
    public func isJWTExpired(buffer: TimeInterval = AuthToken.defaultExpiryBuffer) -> Bool {
        guard let components = try? parseJWT() else { return false }
        return components.isExpired(buffer: buffer)
    }

    /// Time remaining until the JWT expires based on its "exp" claim
    /// Returns nil if token is not a JWT or has no "exp" claim
    public var jwtTimeUntilExpiry: TimeInterval? {
        guard let expDate = jwtExpirationDate else { return nil }
        return expDate.timeIntervalSinceNow
    }
}

// MARK: - Refresh Token JWT Extension

extension AuthToken {

    /// Parse the refresh token as a JWT (if it is a JWT)
    /// - Returns: JWTComponents, or nil if no refresh token or not a valid JWT
    public func parseRefreshTokenJWT() -> JWTComponents? {
        guard let refreshToken = refreshToken else { return nil }
        return try? JWTParser.parse(refreshToken)
    }

    /// Check if the refresh token appears to be a JWT
    public var isRefreshTokenJWT: Bool {
        guard let refreshToken = refreshToken else { return false }
        return refreshToken.split(separator: ".").count == 3
    }
}
