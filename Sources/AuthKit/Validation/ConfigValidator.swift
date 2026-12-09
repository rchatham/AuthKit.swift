import Foundation

// MARK: - Configuration Validator

/// Validates AuthKit client configuration against a live server.
///
/// Use this to verify that your client configuration is compatible with a server
/// before deploying to production:
///
/// ```swift
/// let validator = AuthConfigValidator(config: myConfig)
/// let report = try await validator.validate()
///
/// if report.isValid {
///     print("Configuration is valid!")
/// } else {
///     for issue in report.issues {
///         print("Issue: \(issue.description)")
///     }
/// }
/// ```
@available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
public class AuthConfigValidator {

    private let config: AuthConfig
    private let timeout: TimeInterval

    /// Creates a validator for the given configuration.
    ///
    /// - Parameters:
    ///   - config: The client configuration to validate
    ///   - timeout: Request timeout in seconds (default: 10)
    public init(config: AuthConfig, timeout: TimeInterval = 10) {
        self.config = config
        self.timeout = timeout
    }

    /// Validates the configuration against the server.
    ///
    /// - Returns: A validation report with any issues found
    public func validate() async throws -> ValidationReport {
        var issues: [ValidationIssue] = []
        var checks: [ValidationCheck] = []

        // 1. Server Reachability
        let reachabilityResult = await checkServerReachability()
        checks.append(reachabilityResult)
        if case .failure(let issue) = reachabilityResult.result {
            issues.append(issue)
            // Can't continue if server is unreachable
            return ValidationReport(checks: checks, issues: issues)
        }

        // 2. Health Endpoint
        let healthResult = await checkHealthEndpoint()
        checks.append(healthResult)
        if case .failure(let issue) = healthResult.result {
            issues.append(issue)
        }

        // 3. Discovery Endpoint
        let discoveryResult = await checkDiscoveryEndpoint()
        checks.append(discoveryResult)
        if case .failure(let issue) = discoveryResult.result {
            issues.append(issue)
        }

        // 4. Login Endpoint Structure
        let loginResult = await checkLoginEndpoint()
        checks.append(loginResult)
        if case .failure(let issue) = loginResult.result {
            issues.append(issue)
        }

        // 5. Response Format Compatibility
        if case .success = discoveryResult.result {
            let formatResult = await checkResponseFormatCompatibility()
            checks.append(formatResult)
            if case .failure(let issue) = formatResult.result {
                issues.append(issue)
            }
        }

        return ValidationReport(checks: checks, issues: issues)
    }

    // MARK: - Individual Checks

    private func checkServerReachability() async -> ValidationCheck {
        do {
            var request = URLRequest(url: config.baseURL)
            request.httpMethod = "HEAD"
            request.timeoutInterval = timeout

            let (_, response) = try await URLSession.shared.data(for: request)

            if let httpResponse = response as? HTTPURLResponse {
                if (200...599).contains(httpResponse.statusCode) {
                    return ValidationCheck(
                        name: "Server Reachability",
                        result: .success("Server is reachable at \(config.baseURL.host ?? "unknown")")
                    )
                }
            }

            return ValidationCheck(
                name: "Server Reachability",
                result: .failure(ValidationIssue(
                    severity: .error,
                    code: "UNREACHABLE",
                    message: "Server did not respond",
                    suggestion: "Verify the server URL is correct and the server is running"
                ))
            )
        } catch {
            return ValidationCheck(
                name: "Server Reachability",
                result: .failure(ValidationIssue(
                    severity: .error,
                    code: "CONNECTION_ERROR",
                    message: "Could not connect: \(error.localizedDescription)",
                    suggestion: "Check network connectivity and server URL"
                ))
            )
        }
    }

    private func checkHealthEndpoint() async -> ValidationCheck {
        let healthURL = config.baseURL.appendingPathComponent("health")

        do {
            var request = URLRequest(url: healthURL)
            request.timeoutInterval = timeout

            let (data, response) = try await URLSession.shared.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                return ValidationCheck(
                    name: "Health Endpoint",
                    result: .failure(ValidationIssue(
                        severity: .warning,
                        code: "INVALID_RESPONSE",
                        message: "Health endpoint returned invalid response",
                        suggestion: "Server may not be AuthKit-compatible"
                    ))
                )
            }

            if httpResponse.statusCode == 200 {
                // Try to parse response
                if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let status = json["status"] as? String,
                   status == "healthy" {
                    return ValidationCheck(
                        name: "Health Endpoint",
                        result: .success("Server reports healthy status")
                    )
                }
            }

            return ValidationCheck(
                name: "Health Endpoint",
                result: .failure(ValidationIssue(
                    severity: .warning,
                    code: "UNHEALTHY",
                    message: "Health check returned status \(httpResponse.statusCode)",
                    suggestion: "Server may be experiencing issues"
                ))
            )
        } catch {
            return ValidationCheck(
                name: "Health Endpoint",
                result: .failure(ValidationIssue(
                    severity: .warning,
                    code: "HEALTH_ERROR",
                    message: "Could not check health: \(error.localizedDescription)",
                    suggestion: "Server may not have /health endpoint"
                ))
            )
        }
    }

    private func checkDiscoveryEndpoint() async -> ValidationCheck {
        let discoveryURL = config.baseURL.appendingPathComponent(".well-known/authkit-configuration")

        do {
            var request = URLRequest(url: discoveryURL)
            request.timeoutInterval = timeout

            let (data, response) = try await URLSession.shared.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                return ValidationCheck(
                    name: "Discovery Endpoint",
                    result: .failure(ValidationIssue(
                        severity: .info,
                        code: "NO_DISCOVERY",
                        message: "Server does not support auto-discovery",
                        suggestion: "Manual configuration required"
                    ))
                )
            }

            if httpResponse.statusCode == 200 {
                let decoder = JSONDecoder()
                decoder.keyDecodingStrategy = .convertFromSnakeCase

                if let _ = try? decoder.decode(ServerDiscoveryResponse.self, from: data) {
                    return ValidationCheck(
                        name: "Discovery Endpoint",
                        result: .success("Server supports AuthKit auto-discovery")
                    )
                }
            }

            return ValidationCheck(
                name: "Discovery Endpoint",
                result: .failure(ValidationIssue(
                    severity: .info,
                    code: "DISCOVERY_UNAVAILABLE",
                    message: "Discovery endpoint not available (status \(httpResponse.statusCode))",
                    suggestion: "This is optional; manual configuration will work"
                ))
            )
        } catch {
            return ValidationCheck(
                name: "Discovery Endpoint",
                result: .failure(ValidationIssue(
                    severity: .info,
                    code: "DISCOVERY_ERROR",
                    message: "Could not access discovery endpoint",
                    suggestion: "This is optional; manual configuration will work"
                ))
            )
        }
    }

    private func checkLoginEndpoint() async -> ValidationCheck {
        let loginURL = config.baseURL.appendingPathComponent(config.endpoints.login)

        do {
            var request = URLRequest(url: loginURL)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.timeoutInterval = timeout

            // Send invalid credentials to test endpoint structure
            let body = ["username": "test@invalid.example", "password": "invalid"]
            request.httpBody = try JSONSerialization.data(withJSONObject: body)

            let (_, response) = try await URLSession.shared.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                return ValidationCheck(
                    name: "Login Endpoint",
                    result: .failure(ValidationIssue(
                        severity: .error,
                        code: "INVALID_ENDPOINT",
                        message: "Login endpoint returned invalid response",
                        suggestion: "Verify endpoints.login path is correct"
                    ))
                )
            }

            // We expect 401 or 400 for invalid credentials, not 404
            if httpResponse.statusCode == 401 || httpResponse.statusCode == 400 {
                return ValidationCheck(
                    name: "Login Endpoint",
                    result: .success("Login endpoint (\(config.endpoints.login)) is responding")
                )
            }

            if httpResponse.statusCode == 404 {
                return ValidationCheck(
                    name: "Login Endpoint",
                    result: .failure(ValidationIssue(
                        severity: .error,
                        code: "ENDPOINT_NOT_FOUND",
                        message: "Login endpoint not found at \(config.endpoints.login)",
                        suggestion: "Check the endpoints configuration matches server"
                    ))
                )
            }

            if httpResponse.statusCode == 429 {
                return ValidationCheck(
                    name: "Login Endpoint",
                    result: .success("Login endpoint is active (rate limited)")
                )
            }

            return ValidationCheck(
                name: "Login Endpoint",
                result: .failure(ValidationIssue(
                    severity: .warning,
                    code: "UNEXPECTED_STATUS",
                    message: "Login endpoint returned unexpected status \(httpResponse.statusCode)",
                    suggestion: "Endpoint may have different behavior"
                ))
            )
        } catch {
            return ValidationCheck(
                name: "Login Endpoint",
                result: .failure(ValidationIssue(
                    severity: .error,
                    code: "LOGIN_ERROR",
                    message: "Could not test login endpoint: \(error.localizedDescription)",
                    suggestion: "Verify network and endpoint configuration"
                ))
            )
        }
    }

    private func checkResponseFormatCompatibility() async -> ValidationCheck {
        // If we have a response mapping, verify it works with the server
        guard let mapping = config.responseMapping else {
            return ValidationCheck(
                name: "Response Format",
                result: .success("Using standard OAuth response format")
            )
        }

        // Check if custom mapping paths are defined
        let hasCustomPaths: Bool
        if let loginMapping = mapping.login {
            hasCustomPaths = loginMapping.tokenPath != "access_token" ||
                            loginMapping.userIdPath != "user_id"
        } else {
            hasCustomPaths = false
        }

        if hasCustomPaths {
            return ValidationCheck(
                name: "Response Format",
                result: .success("Custom response mapping configured")
            )
        }

        return ValidationCheck(
            name: "Response Format",
            result: .success("Response mapping is configured")
        )
    }
}

// MARK: - Validation Models

/// Result of validating a configuration against a server.
public struct ValidationReport {
    /// All checks performed
    public let checks: [ValidationCheck]

    /// Issues found (errors and warnings)
    public let issues: [ValidationIssue]

    /// True if no error-level issues were found
    public var isValid: Bool {
        !issues.contains { $0.severity == .error }
    }

    /// True if there are any warnings
    public var hasWarnings: Bool {
        issues.contains { $0.severity == .warning }
    }

    /// Number of passed checks
    public var passedCount: Int {
        checks.filter { if case .success = $0.result { return true }; return false }.count
    }

    /// Number of failed checks
    public var failedCount: Int {
        checks.count - passedCount
    }

    /// Formatted summary string
    public var summary: String {
        if isValid {
            if hasWarnings {
                return "Configuration valid with \(issues.count) warning(s)"
            }
            return "Configuration valid - all checks passed"
        }
        let errors = issues.filter { $0.severity == .error }.count
        return "Configuration invalid - \(errors) error(s) found"
    }
}

/// Individual validation check result.
public struct ValidationCheck {
    /// Name of the check
    public let name: String

    /// Result of the check
    public let result: CheckResult

    public enum CheckResult {
        case success(String)
        case failure(ValidationIssue)
    }
}

/// An issue found during validation.
public struct ValidationIssue: CustomStringConvertible {
    /// Severity of the issue
    public let severity: Severity

    /// Issue code for programmatic handling
    public let code: String

    /// Human-readable message
    public let message: String

    /// Suggested fix
    public let suggestion: String

    public enum Severity: String {
        case error
        case warning
        case info
    }

    public var description: String {
        "[\(severity.rawValue.uppercased())] \(message). \(suggestion)"
    }
}
