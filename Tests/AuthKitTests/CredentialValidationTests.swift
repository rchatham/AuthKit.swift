import XCTest
import AuthKit

final class CredentialValidationTests: XCTestCase {
    func testSignInAllowsPasswordsShorterThanRegistrationMinimum() {
        XCTAssertTrue(
            SignInValidation.canSubmit(
                email: "  person@example.com ",
                password: "short"
            )
        )
        XCTAssertFalse(SignInValidation.canSubmit(email: "   ", password: "short"))
        XCTAssertFalse(SignInValidation.canSubmit(email: "person@example.com", password: ""))
    }

    func testAcceptsTrimmedValidRegistrationFields() {
        let validation = RegistrationValidation.validate(
            name: "  Example Person\n",
            email: "  person@example.com\t",
            password: "password"
        )

        XCTAssertTrue(validation.isValid)
        XCTAssertNil(validation.nameError)
        XCTAssertNil(validation.emailError)
        XCTAssertNil(validation.passwordError)
    }

    func testReportsFieldSpecificRegistrationErrors() {
        let validation = RegistrationValidation.validate(
            name: " \n ",
            email: "not-an-email",
            password: "short"
        )

        XCTAssertFalse(validation.isValid)
        XCTAssertEqual(validation.nameError, "Name is required.")
        XCTAssertEqual(validation.emailError, "Enter a valid email address.")
        XCTAssertEqual(validation.passwordError, "Password must be at least 8 characters.")
    }

    func testRejectsMalformedEmailBoundaries() {
        let invalidEmails = [
            "person@example",
            "person@.example.com",
            "person@example..com",
            "person@example.com.",
            "person@-example.com",
            "person@example-.com",
            ".person@example.com",
            "person.@example.com",
            "person..name@example.com",
            "person @example.com",
            "person@ example.com",
            "person@@example.com",
            "@example.com",
        ]

        for email in invalidEmails {
            let validation = RegistrationValidation.validate(
                name: "Example Person",
                email: email,
                password: "password"
            )
            XCTAssertEqual(
                validation.emailError,
                "Enter a valid email address.",
                "Expected email to be rejected: \(email)"
            )
        }
    }

    func testAcceptsVaporEmailBoundaryCharacters() {
        let validEmails = [
            "person@example.com",
            "person.name+tag@example-domain.com",
            "person_name@example.co.uk",
            "o'connor@example.com",
            "person@VAPOR.codes",
        ]

        for email in validEmails {
            let validation = RegistrationValidation.validate(
                name: "Example Person",
                email: email,
                password: "password"
            )
            XCTAssertNil(validation.emailError, "Expected email to be accepted: \(email)")
        }
    }

    func testEnforcesVaporLocalPartLengthBoundary() {
        let accepted = String(repeating: "a", count: 64) + "@example.com"
        let rejected = String(repeating: "a", count: 65) + "@example.com"

        XCTAssertNil(emailError(for: accepted))
        XCTAssertNotNil(emailError(for: rejected))
    }

    func testEnforcesVaporTotalLengthBoundaryWithOtherwiseValidDomains() {
        let labels = Array(repeating: String(repeating: "a", count: 63), count: 4)
        let exactly320 = "a@" + (labels + [String(repeating: "a", count: 62)]).joined(separator: ".")
        let exactly321 = "a@" + (labels + [String(repeating: "a", count: 63)]).joined(separator: ".")

        XCTAssertEqual(exactly320.count, 320)
        XCTAssertEqual(exactly321.count, 321)
        XCTAssertNil(emailError(for: exactly320))
        XCTAssertNotNil(emailError(for: exactly321))
    }

    private func emailError(for email: String) -> String? {
        RegistrationValidation.validate(
            name: "Example Person",
            email: email,
            password: "password"
        ).emailError
    }

    func testAcceptsExactlyEightCharacterPassword() {
        let validation = RegistrationValidation.validate(
            name: "Example Person",
            email: "person@example.com",
            password: "12345678"
        )

        XCTAssertTrue(validation.isValid)
    }

    func testPolicyControlsNameRequirementAndPasswordLength() {
        let lenient = CredentialPolicy(minimumPasswordLength: 4, requiresName: false)
        let strict = CredentialPolicy(minimumPasswordLength: 12)

        XCTAssertTrue(
            RegistrationValidation.validate(name: "", email: "person@example.com", password: "1234", policy: lenient)
                .isValid)
        XCTAssertEqual(
            RegistrationValidation.validate(
                name: "Example", email: "person@example.com", password: "12345678901", policy: strict
            ).passwordError,
            "Password must be at least 12 characters.")
        XCTAssertEqual(CredentialPolicy.vaporServer, CredentialPolicy(minimumPasswordLength: 8, requiresName: true))
    }

    func testEmailValidatorDoesNotTrim() {
        XCTAssertTrue(EmailValidator.isValid("person@example.com"))
        XCTAssertFalse(EmailValidator.isValid(" person@example.com"))
        XCTAssertFalse(EmailValidator.isValid(""))
    }
}
