import Foundation

/// Detailed information about an account lockout
public struct AccountLockDetails: Equatable, Sendable {
    /// When the account will be unlocked (nil if permanent or unknown)
    public let unlockTime: Date?
    /// Reason for the lockout (e.g., "Too many failed login attempts")
    public let reason: String?
    /// Number of failed attempts that triggered the lockout
    public let failedAttempts: Int?
    /// Maximum allowed attempts before lockout
    public let maxAttempts: Int?

    public init(
        unlockTime: Date? = nil,
        reason: String? = nil,
        failedAttempts: Int? = nil,
        maxAttempts: Int? = nil
    ) {
        self.unlockTime = unlockTime
        self.reason = reason
        self.failedAttempts = failedAttempts
        self.maxAttempts = maxAttempts
    }

    /// Time remaining until account is unlocked (in seconds)
    public var timeUntilUnlock: TimeInterval? {
        guard let unlockTime = unlockTime else { return nil }
        let remaining = unlockTime.timeIntervalSinceNow
        return remaining > 0 ? remaining : nil
    }
}

public enum AuthError: Error, LocalizedError {
    case invalidCredentials
    case networkError(Error)
    case invalidResponse
    case tokenExpired
    case unauthorized
    case serverError(Int, String?)
    case noToken
    case invalidURL
    case decodingError(Error)
    case unknown(Error)
    case refreshNotSupported

    // Enhanced error types for better granularity
    case validationError([String])
    case accountLocked(unlockTime: Date?)
    case accountLockedWithDetails(AccountLockDetails)
    case rateLimited(retryAfter: TimeInterval)
    case emailNotVerified
    case passwordExpired
    case insufficientPermissions
    case configurationError(String)

    // HTTP status code specific errors
    case forbidden(String?)
    case notFound(String?)
    case conflict(String?)
    case unprocessableEntity([String])

    public var errorDescription: String? {
        switch self {
        case .invalidCredentials:
            return "Invalid username or password"
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        case .invalidResponse:
            return "Invalid response from server"
        case .tokenExpired:
            return "Authentication token has expired"
        case .unauthorized:
            return "Unauthorized access"
        case .serverError(let code, let message):
            return "Server error (\(code)): \(message ?? "Unknown error")"
        case .noToken:
            return "No authentication token found"
        case .invalidURL:
            return "Invalid URL"
        case .decodingError(let error):
            return "Failed to decode response: \(error.localizedDescription)"
        case .unknown(let error):
            return "Unknown error: \(error.localizedDescription)"
        case .refreshNotSupported:
            return "Token refresh not supported by this server"
        case .validationError(let errors):
            return "Validation failed: \(errors.joined(separator: ", "))"
        case .accountLocked(let unlockTime):
            if let unlockTime = unlockTime {
                return "Account locked until \(unlockTime)"
            } else {
                return "Account has been locked"
            }
        case .rateLimited(let retryAfter):
            return "Too many requests. Try again in \(Int(retryAfter)) seconds"
        case .emailNotVerified:
            return "Email address not verified. Please check your email"
        case .passwordExpired:
            return "Password has expired. Please reset your password"
        case .insufficientPermissions:
            return "Insufficient permissions for this operation"
        case .configurationError(let message):
            return "Configuration error: \(message)"
        case .forbidden(let message):
            return message ?? "Access forbidden"
        case .notFound(let message):
            return message ?? "Resource not found"
        case .conflict(let message):
            return message ?? "Resource conflict"
        case .unprocessableEntity(let errors):
            return "Unprocessable entity: \(errors.joined(separator: ", "))"
        case .accountLockedWithDetails(let details):
            var message = "Account has been locked"
            if let reason = details.reason {
                message += ": \(reason)"
            }
            if let unlockTime = details.unlockTime {
                let formatter = DateFormatter()
                formatter.dateStyle = .short
                formatter.timeStyle = .short
                message += ". Unlocks at \(formatter.string(from: unlockTime))"
            }
            return message
        }
    }
    
    /// Convenience property to check if error is recoverable
    public var isRecoverable: Bool {
        switch self {
        case .networkError, .rateLimited, .serverError(500...599, _):
            return true
        case .accountLockedWithDetails(let details):
            // Recoverable only if we know when it unlocks
            return details.unlockTime != nil
        case .invalidCredentials, .unauthorized, .tokenExpired, .accountLocked, .emailNotVerified:
            return false
        case .forbidden, .notFound, .conflict, .unprocessableEntity:
            return false
        default:
            return false
        }
    }

    /// Convenience property to get retry delay for recoverable errors
    public var retryDelay: TimeInterval? {
        switch self {
        case .rateLimited(let retryAfter):
            return retryAfter
        case .networkError:
            return 2.0 // Default 2 second delay for network errors
        case .serverError(500...599, _):
            return 5.0 // Default 5 second delay for server errors
        case .accountLockedWithDetails(let details):
            return details.timeUntilUnlock
        default:
            return nil
        }
    }

    /// HTTP status code associated with this error, if applicable
    public var httpStatusCode: Int? {
        switch self {
        case .unauthorized:
            return 401
        case .forbidden:
            return 403
        case .notFound:
            return 404
        case .conflict:
            return 409
        case .unprocessableEntity:
            return 422
        case .rateLimited:
            return 429
        case .serverError(let code, _):
            return code
        default:
            return nil
        }
    }
}

