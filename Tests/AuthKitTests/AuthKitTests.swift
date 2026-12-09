import XCTest
@testable import AuthKit

final class AuthKitTests: XCTestCase {
    func testVersion() throws {
        let authKit = AuthKit.shared
        XCTAssertEqual(authKit.version(), "0.2.0")
        XCTAssertEqual(AuthKit.version, authKit.version())
    }
    
    func testAuthTokenCreation() throws {
        let token = AuthToken(
            accessToken: "test-access-token",
            refreshToken: "test-refresh-token",
            expiresIn: 3600
        )
        
        XCTAssertEqual(token.accessToken, "test-access-token")
        XCTAssertEqual(token.refreshToken, "test-refresh-token")
        XCTAssertEqual(token.tokenType, "Bearer")
        XCTAssertEqual(token.expiresIn, 3600)
        XCTAssertFalse(token.isExpired)
        XCTAssertEqual(token.authorizationHeader, "Bearer test-access-token")
    }
    
    func testTokenExpiration() throws {
        let expiredToken = AuthToken(
            accessToken: "test-token",
            expiresIn: 1,
            createdAt: Date(timeIntervalSinceNow: -2)
        )
        
        XCTAssertTrue(expiredToken.isExpired)
    }
    
    func testAuthCredentials() throws {
        let credentials = AuthCredentials(username: "testuser", password: "testpass")
        XCTAssertEqual(credentials.username, "testuser")
        XCTAssertEqual(credentials.password, "testpass")
    }
    
    func testAuthRegistration() throws {
        let registration = AuthRegistration(
            username: "testuser",
            email: "test@example.com",
            password: "testpass",
            firstName: "Test",
            lastName: "User"
        )
        
        XCTAssertEqual(registration.username, "testuser")
        XCTAssertEqual(registration.email, "test@example.com")
        XCTAssertEqual(registration.password, "testpass")
        XCTAssertEqual(registration.firstName, "Test")
        XCTAssertEqual(registration.lastName, "User")
    }
    
    func testUserProfile() throws {
        let userProfile = UserProfile(
            id: 123,
            username: "testuser",
            email: "test@example.com",
            isAdmin: false,
            createdAt: "2023-01-01T00:00:00Z"
        )
        
        XCTAssertEqual(userProfile.id, 123)
        XCTAssertEqual(userProfile.username, "testuser")
        XCTAssertEqual(userProfile.email, "test@example.com")
        XCTAssertFalse(userProfile.isAdmin)
        XCTAssertEqual(userProfile.createdAt, "2023-01-01T00:00:00Z")
    }
    
    func testAuthEndpointsDefault() throws {
        let endpoints = AuthEndpoints.default
        
        XCTAssertEqual(endpoints.login, "/auth/login")
        XCTAssertEqual(endpoints.register, "/auth/register")
        XCTAssertEqual(endpoints.refresh, "/auth/refresh")
        XCTAssertEqual(endpoints.logout, "/auth/logout")
        XCTAssertEqual(endpoints.validate, "/auth/validate")
        XCTAssertNil(endpoints.profile)
        XCTAssertNil(endpoints.adminUsers)
    }
    
    func testAuthEndpointsTestServer() throws {
        let endpoints = TestServerConfiguration.endpoints

        XCTAssertEqual(endpoints.login, "/login")
        XCTAssertEqual(endpoints.register, "/register")
        XCTAssertEqual(endpoints.refresh, "/refresh")
        XCTAssertEqual(endpoints.logout, "/logout")
        XCTAssertEqual(endpoints.validate, "/verify")
        XCTAssertEqual(endpoints.profile, "/profile")
        XCTAssertEqual(endpoints.adminUsers, "/admin/users")
    }
    
    func testAuthEndpointsCustom() throws {
        let endpoints = AuthEndpoints(
            login: "/custom/login",
            register: "/custom/register",
            refresh: "/custom/refresh",
            logout: "/custom/logout",
            validate: "/custom/validate",
            profile: "/custom/profile",
            adminUsers: "/custom/admin/users"
        )
        
        XCTAssertEqual(endpoints.login, "/custom/login")
        XCTAssertEqual(endpoints.register, "/custom/register")
        XCTAssertEqual(endpoints.refresh, "/custom/refresh")
        XCTAssertEqual(endpoints.logout, "/custom/logout")
        XCTAssertEqual(endpoints.validate, "/custom/validate")
        XCTAssertEqual(endpoints.profile, "/custom/profile")
        XCTAssertEqual(endpoints.adminUsers, "/custom/admin/users")
    }
    
    func testAuthErrorRefreshNotSupported() throws {
        let error = AuthError.refreshNotSupported
        XCTAssertEqual(error.errorDescription, "Token refresh not supported by this server")
    }
    
    func testAuthConfigWithCustomEndpoints() throws {
        let baseURL = URL(string: "https://api.example.com")!
        let customEndpoints = TestServerConfiguration.endpoints
        let config = try! AuthConfig(baseURL: baseURL, endpoints: customEndpoints)

        XCTAssertEqual(config.baseURL, baseURL)
        XCTAssertEqual(config.endpoints.login, "/login")
        XCTAssertEqual(config.endpoints.validate, "/verify")
    }
    
    func testTokenWithoutRefreshToken() throws {
        let token = AuthToken(
            accessToken: "test-token",
            refreshToken: nil,
            tokenType: "Bearer",
            expiresIn: nil,
            scope: nil
        )
        
        XCTAssertEqual(token.accessToken, "test-token")
        XCTAssertNil(token.refreshToken)
        XCTAssertEqual(token.tokenType, "Bearer")
        XCTAssertNil(token.expiresIn)
        XCTAssertNil(token.scope)
        XCTAssertFalse(token.isExpired)
    }
}