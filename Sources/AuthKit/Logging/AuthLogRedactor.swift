import Foundation

/// Removes secrets from request and response data before it is logged.
public enum AuthLogRedactor {
    /// The text that replaces a redacted value.
    public static let placeholder = "<redacted>"

    /// Whether a header, JSON key or query item name is treated as carrying a secret.
    ///
    /// Matching ignores case and punctuation, so `refresh_token`, `refreshToken`
    /// and `X-Refresh-Token` all match. It errs toward redacting too much.
    public static func isSensitive(name: String) -> Bool {
        let normalized = name.lowercased().filter { $0.isLetter || $0.isNumber }
        return sensitiveFragments.contains { normalized.contains($0) }
    }

    /// Returns `headers` with the value of every sensitive header replaced.
    public static func headers(_ headers: [String: String]) -> [String: String] {
        var redacted = headers
        for name in headers.keys where isSensitive(name: name) {
            redacted[name] = placeholder
        }
        return redacted
    }

    /// Describes `url` with user info removed and sensitive query values replaced.
    public static func url(_ url: URL?) -> String {
        guard let url else { return "<no url>" }
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return "<unparseable url>"
        }
        components.user = nil
        components.password = nil
        components.fragment = nil
        components.queryItems = components.queryItems?.map { item in
            isSensitive(name: item.name) ? URLQueryItem(name: item.name, value: placeholder) : item
        }
        return components.string ?? "<unparseable url>"
    }

    /// Describes a request or response body without its secrets.
    ///
    /// A JSON body is re-serialized with the value of every sensitive key
    /// replaced, at any depth, and cut to `limit` characters. A body that is not
    /// JSON is never printed, because its secrets cannot be found; only its size is.
    public static func body(_ data: Data?, limit: Int = 500) -> String {
        guard let data, !data.isEmpty else { return "<empty>" }
        guard let json = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else {
            return "<\(data.count) bytes, not JSON>"
        }
        let redacted = redact(json)
        guard JSONSerialization.isValidJSONObject(redacted),
              let output = try? JSONSerialization.data(withJSONObject: redacted, options: [.sortedKeys]),
              let text = String(data: output, encoding: .utf8)
        else {
            // A bare string, number or boolean could itself be a secret.
            return "<\(data.count) bytes, JSON fragment>"
        }
        guard text.count > limit else { return text }
        return "\(text.prefix(limit))... (\(data.count) bytes total)"
    }

    private static let sensitiveFragments = [
        "password", "passwd", "token", "secret", "authorization", "auth",
        "apikey", "credential", "cookie", "jwt", "code", "otp", "signature",
    ]

    private static func redact(_ value: Any) -> Any {
        if let object = value as? [String: Any] {
            var redacted: [String: Any] = [:]
            for (key, nested) in object {
                redacted[key] = isSensitive(name: key) ? placeholder : redact(nested)
            }
            return redacted
        }
        if let array = value as? [Any] {
            return array.map(redact)
        }
        return value
    }
}
