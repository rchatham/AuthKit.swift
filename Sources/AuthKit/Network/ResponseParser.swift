import Foundation

// MARK: - Flexible Response Parser

/// Parser that extracts values from JSON responses using configurable path mappings
///
/// Supports dot-notation paths for nested values:
/// - Simple path: "token" → extracts from { "token": "abc" }
/// - Nested path: "data.token" → extracts from { "data": { "token": "abc" } }
/// - Deep nesting: "response.data.user.id" → extracts from deeply nested structures
@available(iOS 13.0, macOS 10.15, *)
public struct ResponseParser {

    // MARK: - Value Extraction

    /// Extract a value from a dictionary using a dot-notation path
    ///
    /// - Parameters:
    ///   - path: Dot-notation path (e.g., "data.user.token")
    ///   - dictionary: The dictionary to extract from
    /// - Returns: The value at the specified path, or nil if not found
    ///
    /// Example:
    /// ```swift
    /// let json = ["data": ["user": ["id": 42, "email": "user@example.com"]]]
    /// let userId = ResponseParser.extract(path: "data.user.id", from: json) as? Int  // 42
    /// let email = ResponseParser.extract(path: "data.user.email", from: json) as? String  // "user@example.com"
    /// ```
    public static func extract(path: String, from dictionary: [String: Any]) -> Any? {
        let components = path.split(separator: ".").map(String.init)
        return extract(components: components, from: dictionary)
    }

    /// Extract a typed value from a dictionary using a dot-notation path
    ///
    /// - Parameters:
    ///   - path: Dot-notation path
    ///   - dictionary: The dictionary to extract from
    /// - Returns: The typed value, or nil if not found or wrong type
    public static func extract<T>(path: String, from dictionary: [String: Any]) -> T? {
        return extract(path: path, from: dictionary) as? T
    }

    /// Extract a string value from a dictionary
    public static func extractString(path: String, from dictionary: [String: Any]) -> String? {
        return extract(path: path, from: dictionary)
    }

    /// Extract an integer value from a dictionary
    public static func extractInt(path: String, from dictionary: [String: Any]) -> Int? {
        return extract(path: path, from: dictionary)
    }

    /// Extract a double value from a dictionary
    public static func extractDouble(path: String, from dictionary: [String: Any]) -> Double? {
        return extract(path: path, from: dictionary)
    }

    /// Extract a boolean value from a dictionary
    public static func extractBool(path: String, from dictionary: [String: Any]) -> Bool? {
        return extract(path: path, from: dictionary)
    }

    /// Extract a dictionary value from a dictionary
    public static func extractDictionary(path: String, from dictionary: [String: Any]) -> [String: Any]? {
        return extract(path: path, from: dictionary)
    }

    // MARK: - Tolerant Lookup

    /// A primary path followed by its fallbacks, skipping an unset primary.
    static func paths(_ primary: String?, _ fallbacks: [String]) -> [String] {
        (primary.map { [$0] } ?? []) + fallbacks
    }

    /// The first non-empty string found at any of `paths`, in order.
    static func firstString(at paths: [String], in dictionary: [String: Any]) -> String? {
        for path in paths {
            if let text: String = extract(path: path, from: dictionary), !text.isEmpty {
                return text
            }
        }
        return nil
    }

    /// The first duration found at any of `paths`, given as a number or a numeric string.
    static func firstTimeInterval(at paths: [String], in dictionary: [String: Any]) -> TimeInterval? {
        for path in paths {
            guard let value = extract(path: path, from: dictionary) else { continue }
            if let text = value as? String {
                if let seconds = TimeInterval(text) { return seconds }
            } else if let seconds = value as? Double {
                return seconds
            } else if let seconds = value as? Int {
                return TimeInterval(seconds)
            }
        }
        return nil
    }

    // MARK: - Private Helpers

    private static func extract(components: [String], from dictionary: [String: Any]) -> Any? {
        guard !components.isEmpty else {
            return nil
        }

        // Base case: single component
        if components.count == 1 {
            return dictionary[components[0]]
        }

        // Recursive case: multiple components
        let firstComponent = components[0]
        let remainingComponents = Array(components.dropFirst())

        // Get the nested dictionary
        guard let nestedDict = dictionary[firstComponent] as? [String: Any] else {
            return nil
        }

        // Recursively extract from nested dictionary
        return extract(components: remainingComponents, from: nestedDict)
    }
}

// MARK: - Response Mapping Extensions

@available(iOS 13.0, macOS 10.15, *)
extension ResponseParser {

    /// Parse an AuthToken from a dictionary using a login response mapping
    ///
    /// Each field is read from its configured path, then from its fallback
    /// paths in order. `expires_in` may be a number or a numeric string, and the
    /// user id may be a string or an integer.
    ///
    /// - Parameters:
    ///   - dictionary: The response dictionary
    ///   - mapping: The login response mapping configuration
    /// - Returns: An AuthToken if an access token is present, nil otherwise
    public static func parseAuthToken(
        from dictionary: [String: Any],
        using mapping: LoginResponseMapping
    ) -> AuthToken? {
        guard let accessToken = firstString(
            at: [mapping.tokenPath] + mapping.tokenFallbackPaths, in: dictionary)
        else {
            return nil
        }

        return AuthToken(
            accessToken: accessToken,
            refreshToken: firstString(
                at: paths(mapping.refreshTokenPath, mapping.refreshTokenFallbackPaths), in: dictionary),
            tokenType: firstString(
                at: paths(mapping.tokenTypePath, mapping.tokenTypeFallbackPaths), in: dictionary) ?? "Bearer",
            expiresIn: firstTimeInterval(
                at: paths(mapping.expiresInPath, mapping.expiresInFallbackPaths), in: dictionary),
            scope: firstString(at: paths(mapping.scopePath, []), in: dictionary),
            userId: parseUserIdentifier(from: dictionary, using: mapping)
        )
    }

    /// Parse an AuthToken from a dictionary using a token refresh mapping
    ///
    /// Each field is read from its configured path, then from its fallback
    /// paths in order. `expires_in` may be a number or a numeric string.
    ///
    /// - Parameters:
    ///   - dictionary: The response dictionary
    ///   - mapping: The token refresh mapping configuration
    /// - Returns: An AuthToken if an access token is present, nil otherwise
    public static func parseAuthToken(
        from dictionary: [String: Any],
        using mapping: TokenRefreshMapping
    ) -> AuthToken? {
        guard let accessToken = firstString(
            at: [mapping.tokenPath] + mapping.tokenFallbackPaths, in: dictionary)
        else {
            return nil
        }

        return AuthToken(
            accessToken: accessToken,
            refreshToken: firstString(
                at: paths(mapping.refreshTokenPath, mapping.refreshTokenFallbackPaths), in: dictionary),
            tokenType: firstString(
                at: paths(mapping.tokenTypePath, mapping.tokenTypeFallbackPaths), in: dictionary) ?? "Bearer",
            expiresIn: firstTimeInterval(
                at: paths(mapping.expiresInPath, mapping.expiresInFallbackPaths), in: dictionary),
            scope: firstString(at: paths(mapping.scopePath, []), in: dictionary)
        )
    }

    /// Parse an integer user ID from a dictionary using a login response mapping
    ///
    /// Prefer ``parseUserIdentifier(from:using:)``, which also accepts string
    /// and UUID identifiers.
    ///
    /// - Parameters:
    ///   - dictionary: The response dictionary
    ///   - mapping: The login response mapping configuration
    /// - Returns: A user ID if present and an integer, nil otherwise
    public static func parseUserId(
        from dictionary: [String: Any],
        using mapping: LoginResponseMapping
    ) -> Int? {
        for path in paths(mapping.userIdPath, mapping.userIdFallbackPaths) {
            if let value = extractInt(path: path, from: dictionary) {
                return value
            }
        }
        return nil
    }

    /// Parse a user identifier of any supported shape using a login response mapping
    ///
    /// - Parameters:
    ///   - dictionary: The response dictionary
    ///   - mapping: The login response mapping configuration
    /// - Returns: The identifier as text: a string or UUID as written, or an integer in decimal
    public static func parseUserIdentifier(
        from dictionary: [String: Any],
        using mapping: LoginResponseMapping
    ) -> String? {
        for path in paths(mapping.userIdPath, mapping.userIdFallbackPaths) {
            guard let value = extract(path: path, from: dictionary) else { continue }
            if let text = value as? String {
                if !text.isEmpty { return text }
            } else if let integer = value as? Int {
                return String(integer)
            }
        }
        return nil
    }

    /// Parse a user object from a dictionary using a login response mapping
    ///
    /// - Parameters:
    ///   - dictionary: The response dictionary
    ///   - mapping: The login response mapping configuration
    /// - Returns: A user dictionary if present, nil otherwise
    public static func parseUserObject(
        from dictionary: [String: Any],
        using mapping: LoginResponseMapping
    ) -> [String: Any]? {
        guard let path = mapping.userObjectPath else {
            return nil
        }
        return extractDictionary(path: path, from: dictionary)
    }

    /// Parse a message from a dictionary using a login response mapping
    ///
    /// - Parameters:
    ///   - dictionary: The response dictionary
    ///   - mapping: The login response mapping configuration
    /// - Returns: A message string if present, nil otherwise
    public static func parseMessage(
        from dictionary: [String: Any],
        using mapping: LoginResponseMapping
    ) -> String? {
        guard let path = mapping.messagePath else {
            return nil
        }
        return extractString(path: path, from: dictionary)
    }
}

// MARK: - User Profile Mapping

@available(iOS 13.0, macOS 10.15, *)
extension ResponseParser {

    /// Parse a user profile from a dictionary using a user profile mapping
    ///
    /// The identifier, email, username and admin flag are read from the
    /// mapping's paths, which are absolute from the response root. Everything
    /// else (name, email verification, creation date) is decoded tolerantly from
    /// the object at ``UserProfileMapping/userObjectPath``, or from the root when
    /// that is not set.
    ///
    /// - Parameters:
    ///   - dictionary: The response dictionary
    ///   - mapping: The user profile mapping configuration
    /// - Returns: A profile if the email is present, nil otherwise
    public static func parseUserProfile(
        from dictionary: [String: Any],
        using mapping: UserProfileMapping
    ) -> AuthUserProfile? {
        var user: [String: Any]
        if let objectPath = mapping.userObjectPath {
            user = extractDictionary(path: objectPath, from: dictionary) ?? [:]
        } else {
            user = dictionary
        }

        guard let email = firstString(at: [mapping.emailPath], in: dictionary) else {
            return nil
        }
        user["email"] = email

        // Explicit paths win over whatever the user object holds under the standard keys.
        for key in ["id", "user_id", "userId"] { user[key] = nil }
        if let identifier = extract(path: mapping.userIdPath, from: dictionary),
           identifier is String || identifier is Int {
            user["id"] = identifier
        }
        if let usernamePath = mapping.usernamePath {
            user["username"] = firstString(at: [usernamePath], in: dictionary)
        }
        if let isAdminPath = mapping.isAdminPath {
            for key in ["isAdmin", "is_admin"] { user[key] = nil }
            user["isAdmin"] = extractBool(path: isAdminPath, from: dictionary)
        }

        guard JSONSerialization.isValidJSONObject(user),
              let data = try? JSONSerialization.data(withJSONObject: user)
        else {
            return nil
        }
        return try? JSONDecoder().decode(AuthUserProfile.self, from: data)
    }
}

// MARK: - Fallback Parsing

@available(iOS 13.0, macOS 10.15, *)
extension ResponseParser {

    /// Parse AuthToken with fallback to common path names
    ///
    /// Tries custom mapping first, then falls back to common field names:
    /// - access_token, token, jwt
    /// - refresh_token, refresh
    ///
    /// This provides compatibility when no explicit mapping is configured
    public static func parseAuthTokenWithFallback(
        from dictionary: [String: Any],
        using mapping: LoginResponseMapping?
    ) -> AuthToken? {
        // Try custom mapping first
        if let mapping = mapping,
           let token = parseAuthToken(from: dictionary, using: mapping) {
            return token
        }

        // Fallback to common field names
        let commonTokenPaths = ["access_token", "token", "jwt", "accessToken"]
        guard let accessToken = commonTokenPaths.compactMap({ extractString(path: $0, from: dictionary) }).first else {
            return nil
        }

        let commonRefreshPaths = ["refresh_token", "refresh", "refreshToken"]
        let refreshToken = commonRefreshPaths.compactMap({ extractString(path: $0, from: dictionary) }).first

        let tokenType = extractString(path: "token_type", from: dictionary) ?? "Bearer"
        let expiresIn = extractDouble(path: "expires_in", from: dictionary).map { TimeInterval($0) }

        return AuthToken(
            accessToken: accessToken,
            refreshToken: refreshToken,
            tokenType: tokenType,
            expiresIn: expiresIn
        )
    }
}
