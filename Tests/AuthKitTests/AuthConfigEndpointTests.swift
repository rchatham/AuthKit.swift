import XCTest
@testable import AuthKit

final class AuthConfigEndpointTests: XCTestCase {
    private func config(base: String, endpoints: AuthEndpoints = .default) throws -> AuthConfig {
        try AuthConfig(baseURL: XCTUnwrap(URL(string: base)), endpoints: endpoints)
    }

    func testLeadingSlashIsOptional() throws {
        let withSlash = try config(base: "https://api.example.invalid", endpoints: AuthEndpoints(login: "/login"))
        let without = try config(base: "https://api.example.invalid", endpoints: AuthEndpoints(login: "login"))

        XCTAssertEqual(withSlash.url(for: withSlash.endpoints.login)?.absoluteString, "https://api.example.invalid/login")
        XCTAssertEqual(without.url(for: without.endpoints.login)?.absoluteString, "https://api.example.invalid/login")
    }

    func testEndpointsAppendToBasePathWithOrWithoutTrailingSlash() throws {
        for base in ["https://api.example.invalid/v1", "https://api.example.invalid/v1/"] {
            let config = try config(base: base, endpoints: AuthEndpoints(login: "auth/login", logout: "/logout"))
            XCTAssertEqual(
                config.url(for: config.endpoints.login)?.absoluteString,
                "https://api.example.invalid/v1/auth/login", base)
            XCTAssertEqual(
                config.url(for: config.endpoints.logout)?.absoluteString,
                "https://api.example.invalid/v1/logout", base)
        }
    }

    func testDefaultEndpointsResolveAsBefore() throws {
        let config = try config(base: "https://api.example.invalid")

        XCTAssertEqual(config.url(for: config.endpoints.login)?.path, "/auth/login")
        XCTAssertEqual(config.url(for: config.endpoints.validate)?.absoluteString, "https://api.example.invalid/auth/validate")
        XCTAssertNil(config.url(for: ""))
        XCTAssertNil(config.url(for: "/"))
    }

    func testInvalidEndpointsAreRejectedByName() {
        let cases: [(AuthEndpoints, String)] = [
            (AuthEndpoints(login: ""), "login"),
            (AuthEndpoints(login: "/"), "login"),
            (AuthEndpoints(register: "//auth/register"), "register"),
            (AuthEndpoints(refresh: "/auth//refresh"), "refresh"),
            (AuthEndpoints(logout: "/auth/../logout"), "logout"),
            (AuthEndpoints(validate: "/auth/./validate"), "validate"),
            (AuthEndpoints(login: "https://evil.example.invalid/login"), "login"),
            (AuthEndpoints(login: "/login?next=1"), "login"),
            (AuthEndpoints(login: "/login#frag"), "login"),
            (AuthEndpoints(login: " /login"), "login"),
            (AuthEndpoints(profile: "/me//x"), "profile"),
            (AuthEndpoints(adminUsers: "../admin"), "adminUsers"),
            (AuthEndpoints(verifyEmail: "/verify?token=1"), "verifyEmail"),
            (AuthEndpoints(changePassword: ""), "changePassword"),
        ]

        for (endpoints, name) in cases {
            XCTAssertThrowsError(try config(base: "https://api.example.invalid", endpoints: endpoints)) { error in
                guard case AuthError.configurationError(let message) = error else {
                    return XCTFail("Expected configurationError for \(name), got \(error)")
                }
                XCTAssertTrue(message.contains("The \(name) endpoint"), message)
            }
        }
    }

    func testTrailingSlashIsAllowed() throws {
        let config = try config(base: "https://api.example.invalid", endpoints: AuthEndpoints(login: "auth/login/"))
        XCTAssertEqual(config.url(for: config.endpoints.login)?.absoluteString, "https://api.example.invalid/auth/login/")
    }
}
