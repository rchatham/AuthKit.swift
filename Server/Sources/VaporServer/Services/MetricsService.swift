import Vapor
import Foundation

/// Actor-based service for collecting and exposing Prometheus-compatible metrics.
///
/// Tracks:
/// - Request counts by endpoint and status
/// - Request durations (histogram buckets)
/// - Active sessions
/// - Failed login attempts
/// - Rate limit hits
/// - Token blacklist size
///
/// Metrics are exposed at `/metrics` in Prometheus text format.
actor MetricsService {
    // MARK: - Counter Metrics

    /// Request counts by endpoint and status code
    private var requestCounts: [String: Int] = [:]

    /// Failed login attempt counter
    private var failedLogins: Int = 0

    /// Rate limit hit counter
    private var rateLimitHits: Int = 0

    /// Successful registrations
    private var registrations: Int = 0

    /// Successful logins
    private var successfulLogins: Int = 0

    /// Token refresh operations
    private var tokenRefreshes: Int = 0

    /// Password reset requests
    private var passwordResets: Int = 0

    // MARK: - Gauge Metrics

    /// Current active sessions (approximated by valid tokens)
    private var activeSessions: Int = 0

    /// Token blacklist size
    private var tokenBlacklistSize: Int = 0

    // MARK: - Histogram Metrics

    /// Request duration buckets (in seconds)
    private let durationBuckets: [Double] = [0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1.0, 2.5, 5.0, 10.0]

    /// Request durations by endpoint - bucket index to count
    private var requestDurations: [String: [Int]] = [:]

    /// Sum of all request durations by endpoint
    private var requestDurationSums: [String: Double] = [:]

    /// Total count of requests by endpoint (for histogram)
    private var requestDurationCounts: [String: Int] = [:]

    // MARK: - Service Start Time

    private let startTime: Date

    init() {
        self.startTime = Date()
    }

    // MARK: - Recording Methods

    func recordRequest(endpoint: String, status: Int, durationSeconds: Double) {
        // Increment request counter
        let key = "\(endpoint)_\(status)"
        requestCounts[key, default: 0] += 1

        // Record duration in histogram buckets
        recordDuration(endpoint: endpoint, durationSeconds: durationSeconds)
    }

    func recordFailedLogin() {
        failedLogins += 1
    }

    func recordSuccessfulLogin() {
        successfulLogins += 1
    }

    func recordRegistration() {
        registrations += 1
    }

    func recordTokenRefresh() {
        tokenRefreshes += 1
    }

    func recordPasswordReset() {
        passwordResets += 1
    }

    func recordRateLimitHit() {
        rateLimitHits += 1
    }

    func setActiveSessions(_ count: Int) {
        activeSessions = count
    }

    func setTokenBlacklistSize(_ size: Int) {
        tokenBlacklistSize = size
    }

    private func recordDuration(endpoint: String, durationSeconds: Double) {
        // Initialize buckets if needed
        if requestDurations[endpoint] == nil {
            requestDurations[endpoint] = Array(repeating: 0, count: durationBuckets.count + 1) // +1 for +Inf
        }

        // Find the appropriate bucket
        for (index, bucket) in durationBuckets.enumerated() {
            if durationSeconds <= bucket {
                requestDurations[endpoint]![index] += 1
            }
        }
        // Always increment +Inf bucket
        requestDurations[endpoint]![durationBuckets.count] += 1

        // Update sum and count
        requestDurationSums[endpoint, default: 0] += durationSeconds
        requestDurationCounts[endpoint, default: 0] += 1
    }

    // MARK: - Prometheus Format Export

    func exportPrometheusMetrics() -> String {
        var output = ""

        // Process info
        output += "# HELP authkit_info AuthKit server information\n"
        output += "# TYPE authkit_info gauge\n"
        output += "authkit_info{version=\"\(AppVersion.current)\"} 1\n\n"

        // Process uptime
        let uptime = Date().timeIntervalSince(startTime)
        output += "# HELP authkit_uptime_seconds Time since server start\n"
        output += "# TYPE authkit_uptime_seconds gauge\n"
        output += "authkit_uptime_seconds \(Int(uptime))\n\n"

        // Request counters
        output += "# HELP authkit_requests_total Total HTTP requests by endpoint and status\n"
        output += "# TYPE authkit_requests_total counter\n"
        for (key, count) in requestCounts.sorted(by: { $0.key < $1.key }) {
            let parts = key.split(separator: "_")
            if parts.count >= 2, let status = parts.last {
                let endpoint = parts.dropLast().joined(separator: "_")
                output += "authkit_requests_total{endpoint=\"\(endpoint)\",status=\"\(status)\"} \(count)\n"
            }
        }
        output += "\n"

        // Request duration histogram
        output += "# HELP authkit_request_duration_seconds Request duration in seconds\n"
        output += "# TYPE authkit_request_duration_seconds histogram\n"
        for (endpoint, buckets) in requestDurations.sorted(by: { $0.key < $1.key }) {
            var cumulative = 0
            for (index, bucket) in durationBuckets.enumerated() {
                cumulative += buckets[index]
                output += "authkit_request_duration_seconds_bucket{endpoint=\"\(endpoint)\",le=\"\(bucket)\"} \(cumulative)\n"
            }
            cumulative += buckets[durationBuckets.count]
            output += "authkit_request_duration_seconds_bucket{endpoint=\"\(endpoint)\",le=\"+Inf\"} \(cumulative)\n"
            output += "authkit_request_duration_seconds_sum{endpoint=\"\(endpoint)\"} \(requestDurationSums[endpoint] ?? 0)\n"
            output += "authkit_request_duration_seconds_count{endpoint=\"\(endpoint)\"} \(requestDurationCounts[endpoint] ?? 0)\n"
        }
        output += "\n"

        // Authentication metrics
        output += "# HELP authkit_logins_total Total login attempts\n"
        output += "# TYPE authkit_logins_total counter\n"
        output += "authkit_logins_total{result=\"success\"} \(successfulLogins)\n"
        output += "authkit_logins_total{result=\"failure\"} \(failedLogins)\n\n"

        output += "# HELP authkit_registrations_total Total user registrations\n"
        output += "# TYPE authkit_registrations_total counter\n"
        output += "authkit_registrations_total \(registrations)\n\n"

        output += "# HELP authkit_token_refreshes_total Total token refresh operations\n"
        output += "# TYPE authkit_token_refreshes_total counter\n"
        output += "authkit_token_refreshes_total \(tokenRefreshes)\n\n"

        output += "# HELP authkit_password_resets_total Total password reset requests\n"
        output += "# TYPE authkit_password_resets_total counter\n"
        output += "authkit_password_resets_total \(passwordResets)\n\n"

        // Rate limiting
        output += "# HELP authkit_rate_limit_hits_total Total rate limit violations\n"
        output += "# TYPE authkit_rate_limit_hits_total counter\n"
        output += "authkit_rate_limit_hits_total \(rateLimitHits)\n\n"

        // Gauges
        output += "# HELP authkit_active_sessions Current active sessions\n"
        output += "# TYPE authkit_active_sessions gauge\n"
        output += "authkit_active_sessions \(activeSessions)\n\n"

        output += "# HELP authkit_token_blacklist_size Current token blacklist size\n"
        output += "# TYPE authkit_token_blacklist_size gauge\n"
        output += "authkit_token_blacklist_size \(tokenBlacklistSize)\n\n"

        return output
    }
}

// MARK: - Storage Key

struct MetricsServiceKey: StorageKey {
    typealias Value = MetricsService
}

extension Application {
    var metricsService: MetricsService {
        get {
            if let existing = storage[MetricsServiceKey.self] {
                return existing
            }
            let service = MetricsService()
            storage[MetricsServiceKey.self] = service
            return service
        }
        set {
            storage[MetricsServiceKey.self] = newValue
        }
    }
}

extension Request {
    var metrics: MetricsService {
        application.metricsService
    }
}
