import AuthKit
import Foundation

@main
struct AuthCLI {
    static func main() async {
        let cli = AuthCLIApp()
        await cli.run()
    }
}

struct AuthCLIApp {
    private let authClient: AuthClient

    init() {
        print("🔐 AuthKit CLI Tool - Configuration")
        print(String(repeating: "=", count: 40))

        let config: AuthConfig
        do {
            config = try Self.getConfiguration()
        } catch {
            print("❌ Configuration error: \(error.localizedDescription)")
            exit(1)
        }
        self.authClient = AuthClient(config: config)

        print()
        print("🔧 Configuration Complete!")
        print("   Server: \(config.baseURL.absoluteString)")
        print("   Login: \(config.endpoints.login)")
        print("   Register: \(config.endpoints.register)")
        print("   Refresh: \(config.endpoints.refresh)")
        print("   Logout: \(config.endpoints.logout)")
        print("   Validate: \(config.endpoints.validate)")
        if let profile = config.endpoints.profile {
            print("   Profile: \(profile)")
        }
        if let adminUsers = config.endpoints.adminUsers {
            print("   Admin Users: \(adminUsers)")
        }
        print()
    }

    private static func getConfiguration() throws -> AuthConfig {
        // Try to get server URL from environment variable first
        let baseURL: URL
        if let serverURL = ProcessInfo.processInfo.environment["AUTH_SERVER_URL"],
            let url = URL(string: serverURL)
        {
            print("✅ Using AUTH_SERVER_URL from environment: \(serverURL)")
            baseURL = url
        } else {
            baseURL = promptForServerURL()
        }

        // Check if we have all endpoint environment variables
        let envEndpoints = [
            "AUTH_LOGIN_PATH": ProcessInfo.processInfo.environment["AUTH_LOGIN_PATH"],
            "AUTH_REGISTER_PATH": ProcessInfo.processInfo.environment["AUTH_REGISTER_PATH"],
            "AUTH_REFRESH_PATH": ProcessInfo.processInfo.environment["AUTH_REFRESH_PATH"],
            "AUTH_LOGOUT_PATH": ProcessInfo.processInfo.environment["AUTH_LOGOUT_PATH"],
            "AUTH_VALIDATE_PATH": ProcessInfo.processInfo.environment["AUTH_VALIDATE_PATH"],
            "AUTH_PROFILE_PATH": ProcessInfo.processInfo.environment["AUTH_PROFILE_PATH"],
            "AUTH_ADMIN_USERS_PATH": ProcessInfo.processInfo.environment["AUTH_ADMIN_USERS_PATH"],
        ]

        let hasAllEndpoints = envEndpoints.values.compactMap { $0 }.count >= 5  // profile and admin are optional

        let endpoints: AuthEndpoints
        if hasAllEndpoints {
            print("✅ Using endpoint paths from environment variables")
            endpoints = AuthEndpoints(
                login: envEndpoints["AUTH_LOGIN_PATH"]!!,
                register: envEndpoints["AUTH_REGISTER_PATH"]!!,
                refresh: envEndpoints["AUTH_REFRESH_PATH"]!!,
                logout: envEndpoints["AUTH_LOGOUT_PATH"]!!,
                validate: envEndpoints["AUTH_VALIDATE_PATH"]!!,
                profile: envEndpoints["AUTH_PROFILE_PATH"] ?? nil,
                adminUsers: envEndpoints["AUTH_ADMIN_USERS_PATH"] ?? nil
            )
        } else {
            // Check if user wants to configure endpoints manually
            if ProcessInfo.processInfo.environment["AUTH_INTERACTIVE_CONFIG"] == "true" {
                endpoints = promptForEndpoints()
            } else {
                // Default to test server endpoints (auth.reidchatham.com format)
                endpoints = TestServerConfiguration.endpoints
                print("✅ Using test server endpoints (default)")
                print("   💡 Set AUTH_INTERACTIVE_CONFIG=true to configure endpoints manually")
            }
        }

        return try AuthConfig(baseURL: baseURL, endpoints: endpoints, responseMapping: TestServerConfiguration.responseMapping)
    }

    private static func promptForServerURL() -> URL {
        print()
        print("📡 Server Configuration")
        print(String(repeating: "-", count: 25))

        while true {
            print("Enter your authentication server URL: ", terminator: "")
            guard let input = readLine()?.trimmingCharacters(in: .whitespaces),
                !input.isEmpty
            else {
                print("❌ Server URL cannot be empty. Please try again.")
                continue
            }

            // Add https:// if no protocol specified
            let urlString =
                input.hasPrefix("http://") || input.hasPrefix("https://")
                ? input : "https://\(input)"

            guard let url = URL(string: urlString) else {
                print("❌ Invalid URL format. Please try again.")
                print("   Example: https://api.example.com or api.example.com")
                continue
            }

            return url
        }
    }

    private static func promptForEndpoints() -> AuthEndpoints {
        print()
        print("🛠️  Endpoint Configuration")
        print(String(repeating: "-", count: 25))
        print("Configure your API endpoint paths (press Enter for defaults):")
        print()

        let loginPath = promptForEndpoint(
            name: "Login",
            defaultPath: "/auth/login"
        )

        let registerPath = promptForEndpoint(
            name: "Register",
            defaultPath: "/auth/register"
        )

        let refreshPath = promptForEndpoint(
            name: "Refresh Token",
            defaultPath: "/auth/refresh"
        )

        let logoutPath = promptForEndpoint(
            name: "Logout",
            defaultPath: "/auth/logout"
        )

        let validatePath = promptForEndpoint(
            name: "Validate Token",
            defaultPath: "/auth/validate"
        )

        let profilePath = promptForOptionalEndpoint(
            name: "Profile",
            defaultPath: "/profile"
        )

        let adminUsersPath = promptForOptionalEndpoint(
            name: "Admin Users",
            defaultPath: "/admin/users"
        )

        return AuthEndpoints(
            login: loginPath,
            register: registerPath,
            refresh: refreshPath,
            logout: logoutPath,
            validate: validatePath,
            profile: profilePath,
            adminUsers: adminUsersPath
        )
    }

    private static func promptForEndpoint(name: String, defaultPath: String) -> String {
        print("\(name) endpoint [default: \(defaultPath)]: ", terminator: "")
        let input = readLine()?.trimmingCharacters(in: .whitespaces)

        if let input = input, !input.isEmpty {
            // Ensure path starts with /
            let path = input.hasPrefix("/") ? input : "/\(input)"
            print("   ✓ \(name): \(path)")
            return path
        } else {
            print("   ✓ \(name): \(defaultPath) (default)")
            return defaultPath
        }
    }

    private static func promptForOptionalEndpoint(name: String, defaultPath: String) -> String? {
        print("\(name) endpoint [default: \(defaultPath), 'none' to skip]: ", terminator: "")
        let input = readLine()?.trimmingCharacters(in: .whitespaces)

        if let input = input, !input.isEmpty {
            if input.lowercased() == "none" {
                print("   ✓ \(name): Not configured")
                return nil
            }
            // Ensure path starts with /
            let path = input.hasPrefix("/") ? input : "/\(input)"
            print("   ✓ \(name): \(path)")
            return path
        } else {
            print("   ✓ \(name): \(defaultPath) (default)")
            return defaultPath
        }
    }

    func run() async {
        print("🔐 AuthKit CLI Tool")
        print("Type 'help' for available commands or 'quit' to exit")
        print()

        var currentToken: AuthToken?

        while true {
            print("authcli> ", terminator: "")

            guard let input = readLine()?.trimmingCharacters(in: .whitespaces) else {
                continue
            }

            let components = input.components(separatedBy: .whitespaces)
            guard let command = components.first?.lowercased() else {
                continue
            }

            switch command {
            case "help":
                printHelp()

            case "login":
                currentToken = await handleLogin()

            case "register":
                currentToken = await handleRegister()

            case "refresh":
                if let token = currentToken {
                    currentToken = await handleRefresh(token: token)
                } else {
                    print("❌ No token available. Please login first.")
                }

            case "validate", "verify":
                if let token = currentToken {
                    await handleValidate(token: token)
                } else {
                    print("❌ No token available. Please login first.")
                }

            case "profile":
                if let token = currentToken {
                    await handleProfile(token: token)
                } else {
                    print("❌ No token available. Please login first.")
                }

            case "users":
                if let token = currentToken {
                    await handleListUsers(token: token)
                } else {
                    print("❌ No token available. Please login first.")
                }

            case "logout":
                if let token = currentToken {
                    await handleLogout(token: token)
                    currentToken = nil
                } else {
                    print("❌ No token available. Please login first.")
                }

            case "status":
                printStatus(token: currentToken)

            case "quit", "exit":
                print("👋 Goodbye!")
                return

            default:
                print("❌ Unknown command: \(command)")
                print("Type 'help' for available commands")
            }

            print()
        }
    }

    private func printHelp() {
        print("Available commands:")
        print("  login     - Login with username and password")
        print("  register  - Register a new user account")
        print("  refresh   - Refresh the current token")
        print("  validate  - Validate/verify the current token")
        print("  verify    - Alias for validate")
        print("  profile   - Get user profile information")
        print("  users     - List all users (admin only)")
        print("  logout    - Logout and invalidate token")
        print("  status    - Show current authentication status")
        print("  help      - Show this help message")
        print("  quit      - Exit the application")
    }

    private func printStatus(token: AuthToken?) {
        if let token = token {
            print("✅ Authenticated")
            print("   Access Token: \(String(token.accessToken.prefix(20)))...")
            print("   Token Type: \(token.tokenType)")
            if let expiresIn = token.expiresIn {
                print("   Expires In: \(expiresIn) seconds")
            }
            if let scope = token.scope {
                print("   Scope: \(scope)")
            }
        } else {
            print("❌ Not authenticated")
        }
    }

    private func handleLogin() async -> AuthToken? {
        print("Enter username: ", terminator: "")
        guard let username = readLine()?.trimmingCharacters(in: .whitespaces),
            !username.isEmpty
        else {
            print("❌ Username cannot be empty")
            return nil
        }

        print("Enter password: ", terminator: "")
        guard let password = readLine()?.trimmingCharacters(in: .whitespaces),
            !password.isEmpty
        else {
            print("❌ Password cannot be empty")
            return nil
        }

        let credentials = AuthCredentials(username: username, password: password)

        do {
            print("🔄 Logging in...")
            let token = try await authClient.login(credentials: credentials)
            print("✅ Login successful!")
            return token
        } catch {
            print("❌ Login failed: \(error.localizedDescription)")
            return nil
        }
    }

    private func handleRegister() async -> AuthToken? {
        print("Enter username: ", terminator: "")
        guard let username = readLine()?.trimmingCharacters(in: .whitespaces),
            !username.isEmpty
        else {
            print("❌ Username cannot be empty")
            return nil
        }

        print("Enter email: ", terminator: "")
        guard let email = readLine()?.trimmingCharacters(in: .whitespaces),
            !email.isEmpty
        else {
            print("❌ Email cannot be empty")
            return nil
        }

        print("Enter password: ", terminator: "")
        guard let password = readLine()?.trimmingCharacters(in: .whitespaces),
            !password.isEmpty
        else {
            print("❌ Password cannot be empty")
            return nil
        }

        print("Enter first name (optional): ", terminator: "")
        let firstName = readLine()?.trimmingCharacters(in: .whitespaces)
        let firstNameValue = firstName?.isEmpty == true ? nil : firstName

        print("Enter last name (optional): ", terminator: "")
        let lastName = readLine()?.trimmingCharacters(in: .whitespaces)
        let lastNameValue = lastName?.isEmpty == true ? nil : lastName

        let registration = AuthRegistration(
            username: username,
            email: email,
            password: password,
            firstName: firstNameValue,
            lastName: lastNameValue
        )

        do {
            print("🔄 Registering...")
            let token = try await authClient.register(registration: registration)
            print("✅ Registration successful!")
            return token
        } catch {
            print("❌ Registration failed: \(error.localizedDescription)")
            return nil
        }
    }

    private func handleRefresh(token: AuthToken) async -> AuthToken? {
        do {
            print("🔄 Refreshing token...")
            let newToken = try await authClient.refreshToken(token)
            print("✅ Token refreshed successfully!")
            return newToken
        } catch {
            print("❌ Token refresh failed: \(error.localizedDescription)")
            return nil
        }
    }

    private func handleValidate(token: AuthToken) async {
        do {
            print("🔄 Validating token...")
            let isValid = try await authClient.validateToken(token)
            if isValid {
                print("✅ Token is valid")
            } else {
                print("❌ Token is invalid")
            }
        } catch {
            print("❌ Token validation failed: \(error.localizedDescription)")
        }
    }

    private func handleLogout(token: AuthToken) async {
        do {
            print("🔄 Logging out...")
            try await authClient.logout(token: token)
            print("✅ Logout successful!")
        } catch {
            print("❌ Logout failed: \(error.localizedDescription)")
        }
    }

    private func handleProfile(token: AuthToken) async {
        do {
            print("🔄 Fetching profile...")
            let profile = try await authClient.getProfile(token: token)
            print("✅ Profile retrieved successfully!")
            print("   ID: \(profile.id)")
            print("   Username: \(profile.username)")
            print("   Email: \(profile.email)")
            print("   Is Admin: \(profile.isAdmin)")
            if let createdAt = profile.createdAt {
                print("   Created: \(createdAt)")
            }
        } catch {
            print("❌ Profile request failed: \(error.localizedDescription)")
        }
    }

    private func handleListUsers(token: AuthToken) async {
        do {
            print("🔄 Fetching users list...")
            let users = try await authClient.listUsers(token: token)
            print("✅ Users list retrieved successfully!")
            print("   Total users: \(users.count)")
            print()
            for user in users {
                print("   ID: \(user.id)")
                print("   Username: \(user.username)")
                print("   Email: \(user.email)")
                print("   Is Admin: \(user.isAdmin)")
                if let createdAt = user.createdAt {
                    print("   Created: \(createdAt)")
                }
                print("   " + String(repeating: "-", count: 30))
            }
        } catch {
            print("❌ Users request failed: \(error.localizedDescription)")
        }
    }
}

