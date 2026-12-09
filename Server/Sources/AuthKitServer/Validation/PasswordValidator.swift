import Foundation

/// Result of password validation with detailed errors
public struct PasswordValidationResult: Sendable, Equatable {
    /// Whether the password is valid
    public let isValid: Bool
    /// List of validation errors (empty if valid)
    public let errors: [String]

    public init(errors: [String]) {
        self.isValid = errors.isEmpty
        self.errors = errors
    }

    /// A valid result with no errors
    public static let valid = PasswordValidationResult(errors: [])
}

/// Configurable password validation rules
public struct PasswordValidator: Sendable, Equatable {
    /// Minimum password length
    public let minLength: Int
    /// Maximum password length
    public let maxLength: Int
    /// Require at least one uppercase letter
    public let requireUppercase: Bool
    /// Require at least one lowercase letter
    public let requireLowercase: Bool
    /// Require at least one digit
    public let requireDigit: Bool
    /// Require at least one special character
    public let requireSpecialChar: Bool
    /// Characters considered "special"
    public let specialCharacters: String

    public init(
        minLength: Int = 8,
        maxLength: Int = 128,
        requireUppercase: Bool = false,
        requireLowercase: Bool = false,
        requireDigit: Bool = false,
        requireSpecialChar: Bool = false,
        specialCharacters: String = "!@#$%^&*(),.?\":{}|<>-_=+[]\\;'/"
    ) {
        self.minLength = minLength
        self.maxLength = maxLength
        self.requireUppercase = requireUppercase
        self.requireLowercase = requireLowercase
        self.requireDigit = requireDigit
        self.requireSpecialChar = requireSpecialChar
        self.specialCharacters = specialCharacters
    }

    /// Validate a password and return detailed results
    /// - Parameter password: The password to validate
    /// - Returns: Validation result with any errors
    public func validate(_ password: String) -> PasswordValidationResult {
        var errors: [String] = []

        if password.count < minLength {
            errors.append("Password must be at least \(minLength) characters")
        }
        if password.count > maxLength {
            errors.append("Password must be at most \(maxLength) characters")
        }
        if requireUppercase && !password.contains(where: { $0.isUppercase }) {
            errors.append("Password must contain at least one uppercase letter")
        }
        if requireLowercase && !password.contains(where: { $0.isLowercase }) {
            errors.append("Password must contain at least one lowercase letter")
        }
        if requireDigit && !password.contains(where: { $0.isNumber }) {
            errors.append("Password must contain at least one digit")
        }
        if requireSpecialChar && !password.contains(where: { specialCharacters.contains($0) }) {
            errors.append("Password must contain at least one special character")
        }

        return PasswordValidationResult(errors: errors)
    }

    /// Simple validity check
    /// - Parameter password: The password to validate
    /// - Returns: True if the password meets all requirements
    public func isValid(_ password: String) -> Bool {
        validate(password).isValid
    }

    /// Default validator matching current behavior (8+ chars)
    public static let `default` = PasswordValidator(minLength: 8)

    /// Strict validator requiring complexity
    public static let strict = PasswordValidator(
        minLength: 12,
        requireUppercase: true,
        requireLowercase: true,
        requireDigit: true,
        requireSpecialChar: true
    )
}
