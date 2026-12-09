import Foundation

/// Errors that can occur during JWT parsing
public enum JWTParseError: Error, LocalizedError {
    case invalidFormat
    case invalidBase64
    case invalidJSON
    case missingClaim(String)
    case invalidClaimType(String, expected: String)

    public var errorDescription: String? {
        switch self {
        case .invalidFormat:
            return "Invalid JWT format. Expected three parts separated by dots."
        case .invalidBase64:
            return "Invalid Base64URL encoding in JWT"
        case .invalidJSON:
            return "Invalid JSON in JWT payload"
        case .missingClaim(let claim):
            return "Missing required claim: \(claim)"
        case .invalidClaimType(let claim, let expected):
            return "Invalid type for claim '\(claim)'. Expected \(expected)"
        }
    }
}

/// Represents the parsed components of a JWT
public struct JWTComponents {
    /// The JWT header as a dictionary
    public let header: [String: Any]

    /// The JWT payload/claims as a dictionary
    public let payload: [String: Any]

    /// The raw signature string (Base64URL encoded)
    public let signature: String

    /// The original JWT string
    public let rawToken: String

    // MARK: - Standard Claims

    /// The "sub" (subject) claim - typically the user ID
    public var subject: String? {
        return payload["sub"] as? String
    }

    /// The "iss" (issuer) claim
    public var issuer: String? {
        return payload["iss"] as? String
    }

    /// The "aud" (audience) claim - can be string or array of strings
    public var audience: [String]? {
        if let aud = payload["aud"] as? String {
            return [aud]
        }
        return payload["aud"] as? [String]
    }

    /// The "exp" (expiration time) claim as a Unix timestamp
    public var expirationTime: TimeInterval? {
        if let exp = payload["exp"] as? TimeInterval {
            return exp
        }
        if let exp = payload["exp"] as? Int {
            return TimeInterval(exp)
        }
        return nil
    }

    /// The "exp" (expiration time) claim as a Date
    public var expirationDate: Date? {
        guard let exp = expirationTime else { return nil }
        return Date(timeIntervalSince1970: exp)
    }

    /// The "iat" (issued at) claim as a Unix timestamp
    public var issuedAt: TimeInterval? {
        if let iat = payload["iat"] as? TimeInterval {
            return iat
        }
        if let iat = payload["iat"] as? Int {
            return TimeInterval(iat)
        }
        return nil
    }

    /// The "iat" (issued at) claim as a Date
    public var issuedAtDate: Date? {
        guard let iat = issuedAt else { return nil }
        return Date(timeIntervalSince1970: iat)
    }

    /// The "nbf" (not before) claim as a Unix timestamp
    public var notBefore: TimeInterval? {
        if let nbf = payload["nbf"] as? TimeInterval {
            return nbf
        }
        if let nbf = payload["nbf"] as? Int {
            return TimeInterval(nbf)
        }
        return nil
    }

    /// The "nbf" (not before) claim as a Date
    public var notBeforeDate: Date? {
        guard let nbf = notBefore else { return nil }
        return Date(timeIntervalSince1970: nbf)
    }

    /// The "jti" (JWT ID) claim
    public var jwtId: String? {
        return payload["jti"] as? String
    }

    // MARK: - Header Claims

    /// The "alg" (algorithm) header parameter
    public var algorithm: String? {
        return header["alg"] as? String
    }

    /// The "typ" (type) header parameter
    public var type: String? {
        return header["typ"] as? String
    }

    // MARK: - Convenience Methods

    /// Check if the token is expired based on the "exp" claim
    /// - Parameter buffer: Safety buffer in seconds (default: 0)
    /// - Returns: true if expired or will expire within buffer, false if no exp claim
    public func isExpired(buffer: TimeInterval = 0) -> Bool {
        guard let expDate = expirationDate else { return false }
        return Date().addingTimeInterval(buffer) >= expDate
    }

    /// Get a claim value with type casting
    /// - Parameters:
    ///   - key: The claim key
    ///   - type: The expected type
    /// - Returns: The claim value cast to the specified type, or nil
    public func claim<T>(_ key: String, as type: T.Type = T.self) -> T? {
        return payload[key] as? T
    }

    /// Get a required claim value, throwing if missing or wrong type
    /// - Parameters:
    ///   - key: The claim key
    ///   - type: The expected type
    /// - Returns: The claim value
    /// - Throws: JWTParseError if claim is missing or wrong type
    public func requiredClaim<T>(_ key: String, as type: T.Type = T.self) throws -> T {
        guard let value = payload[key] else {
            throw JWTParseError.missingClaim(key)
        }
        guard let typed = value as? T else {
            throw JWTParseError.invalidClaimType(key, expected: String(describing: type))
        }
        return typed
    }
}

/// Utility for parsing JWT tokens without cryptographic verification
///
/// This parser extracts header and payload claims from JWT tokens. It does NOT
/// verify signatures - signature validation should be done server-side.
///
/// Example usage:
/// ```swift
/// let jwt = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9..."
/// let components = try JWTParser.parse(jwt)
/// print(components.subject)  // User ID from "sub" claim
/// print(components.expirationDate)  // Token expiry
/// ```
public enum JWTParser {

    /// Parse a JWT token string into its components
    /// - Parameter token: The JWT token string
    /// - Returns: JWTComponents containing header, payload, and signature
    /// - Throws: JWTParseError if the token is malformed
    public static func parse(_ token: String) throws -> JWTComponents {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)

        guard parts.count == 3 else {
            throw JWTParseError.invalidFormat
        }

        let headerData = try decodeBase64URL(String(parts[0]))
        let payloadData = try decodeBase64URL(String(parts[1]))
        let signature = String(parts[2])

        let header = try parseJSON(headerData)
        let payload = try parseJSON(payloadData)

        return JWTComponents(
            header: header,
            payload: payload,
            signature: signature,
            rawToken: token
        )
    }

    /// Decode a Base64URL encoded string
    /// - Parameter string: Base64URL encoded string
    /// - Returns: Decoded data
    /// - Throws: JWTParseError.invalidBase64 if decoding fails
    public static func decodeBase64URL(_ string: String) throws -> Data {
        // Convert Base64URL to standard Base64
        var base64 = string
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")

        // Add padding if necessary
        let paddingLength = (4 - base64.count % 4) % 4
        base64 += String(repeating: "=", count: paddingLength)

        guard let data = Data(base64Encoded: base64) else {
            throw JWTParseError.invalidBase64
        }

        return data
    }

    /// Parse JSON data into a dictionary
    /// - Parameter data: JSON data
    /// - Returns: Parsed dictionary
    /// - Throws: JWTParseError.invalidJSON if parsing fails
    private static func parseJSON(_ data: Data) throws -> [String: Any] {
        do {
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw JWTParseError.invalidJSON
            }
            return json
        } catch {
            throw JWTParseError.invalidJSON
        }
    }
}
