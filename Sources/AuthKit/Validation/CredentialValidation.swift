import Foundation

/// The rules credentials must meet before a form is submitted.
public struct CredentialPolicy: Equatable, Sendable {
    /// The fewest characters a new password may have.
    public var minimumPasswordLength: Int
    /// Whether registration needs a non-blank name.
    public var requiresName: Bool

    public init(minimumPasswordLength: Int = 8, requiresName: Bool = true) {
        self.minimumPasswordLength = minimumPasswordLength
        self.requiresName = requiresName
    }

    /// The rules AuthKit's own Vapor server enforces: a name, and a password of at least 8 characters.
    public static let vaporServer = CredentialPolicy()
}

/// Checks email addresses with the same rules Vapor's `.email` validator applies.
///
/// Validating on the client with the server's rules means a form never submits
/// an address the server will reject, and never rejects one it would accept.
public enum EmailValidator {
    /// The longest address accepted, in characters.
    public static let maximumLength = 320
    /// The longest local part (before the `@`) accepted, in characters.
    public static let maximumLocalPartLength = 64

    /// Whether `email` is a well-formed address. Surrounding whitespace is not trimmed.
    public static func isValid(_ email: String) -> Bool {
        guard email.count <= maximumLength,
              let range = email.range(of: vaporPattern, options: .regularExpression),
              range.lowerBound == email.startIndex,
              range.upperBound == email.endIndex,
              let localPart = email.split(separator: "@").first,
              localPart.count <= maximumLocalPartLength
        else {
            return false
        }
        return true
    }

    // Mirrors Vapor 4.119.2's Validator<String>.email pattern.
    static let vaporPattern: String = """
    (?:[a-zA-Z0-9!#$%\\&'*+/=?\\^_`{|}~-]+(?:\\.[a-zA-Z0-9!#$%\\&'*+/=?\\^_`{|}\
    ~-]+)*|\"(?:[\\x01-\\x08\\x0b\\x0c\\x0e-\\x1f\\x21\\x23-\\x5b\\x5d-\\\
    x7f]|\\\\[\\x01-\\x09\\x0b\\x0c\\x0e-\\x7f])*\")@(?:(?:[a-zA-Z0-9](?:[a-\
    zA-Z0-9-]*[a-zA-Z0-9])?\\.)+[a-z0-9](?:[a-z0-9-]*[a-z0-9])?|\\[(?:(?:25[0-5\
    ]|2[0-4][0-9]|[01]?[0-9][0-9]?)\\.){3}(?:25[0-5]|2[0-4][0-9]|[01]?[0-\
    9][0-9]?|[a-z0-9-]*[a-z0-9]:(?:[\\x01-\\x08\\x0b\\x0c\\x0e-\\x1f\\x21\
    -\\x5a\\x53-\\x7f]|\\\\[\\x01-\\x09\\x0b\\x0c\\x0e-\\x7f])+)\\])
    """
}

/// Decides whether a sign-in form has enough to submit.
///
/// Sign-in deliberately does not apply registration rules: an account created
/// under an older, shorter password minimum must still be able to sign in.
public enum SignInValidation {
    /// Whether the email is non-blank and the password is non-empty.
    public static func canSubmit(email: String, password: String) -> Bool {
        !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !password.isEmpty
    }
}

/// The result of checking a registration form, with one message per invalid field.
public struct RegistrationValidation: Equatable, Sendable {
    /// Why the name is invalid, or nil when it is acceptable.
    public let nameError: String?
    /// Why the email is invalid, or nil when it is acceptable.
    public let emailError: String?
    /// Why the password is invalid, or nil when it is acceptable.
    public let passwordError: String?

    /// Whether every field is acceptable.
    public var isValid: Bool {
        nameError == nil && emailError == nil && passwordError == nil
    }

    public init(nameError: String? = nil, emailError: String? = nil, passwordError: String? = nil) {
        self.nameError = nameError
        self.emailError = emailError
        self.passwordError = passwordError
    }

    /// Checks a registration form against `policy`.
    ///
    /// The name and email are trimmed of surrounding whitespace first; the password is not.
    public static func validate(
        name: String,
        email: String,
        password: String,
        policy: CredentialPolicy = .vaporServer
    ) -> RegistrationValidation {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)

        return RegistrationValidation(
            nameError: policy.requiresName && trimmedName.isEmpty ? "Name is required." : nil,
            emailError: EmailValidator.isValid(trimmedEmail) ? nil : "Enter a valid email address.",
            passwordError: password.count >= policy.minimumPasswordLength
                ? nil
                : "Password must be at least \(policy.minimumPasswordLength) characters."
        )
    }
}
