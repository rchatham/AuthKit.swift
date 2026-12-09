import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// An inspector that collects request metrics
///
/// Use this inspector to track API performance and success rates:
///
/// ```swift
/// let metrics = MetricsInspector()
/// session.addInspector(metrics)
///
/// // Make some requests...
///
/// let current = await metrics.metrics
/// print("Total requests: \(current.totalRequests)")
/// print("Success rate: \(current.successRate * 100)%")
/// print("Average duration: \(current.averageDuration)s")
/// ```
///
/// You can also receive real-time updates:
/// ```swift
/// let metrics = MetricsInspector { updated in
///     print("Requests so far: \(updated.totalRequests)")
/// }
/// ```
@available(iOS 13.0, macOS 10.15, tvOS 13.0, watchOS 6.0, *)
public actor MetricsInspector: RequestResponseInspector {
    /// Unique identifier for this inspector
    public nonisolated let identifier: String

    /// Collected metrics data
    public struct Metrics: Sendable {
        /// Total number of requests made
        public var totalRequests: Int = 0

        /// Number of successful requests (2xx status codes)
        public var successfulRequests: Int = 0

        /// Number of failed requests (non-2xx status codes)
        public var failedRequests: Int = 0

        /// Total time spent on all requests
        public var totalDuration: TimeInterval = 0

        /// Average request duration
        public var averageDuration: TimeInterval {
            totalRequests > 0 ? totalDuration / Double(totalRequests) : 0
        }

        /// Success rate (0.0 to 1.0)
        public var successRate: Double {
            totalRequests > 0 ? Double(successfulRequests) / Double(totalRequests) : 0
        }

        /// Failure rate (0.0 to 1.0)
        public var failureRate: Double {
            totalRequests > 0 ? Double(failedRequests) / Double(totalRequests) : 0
        }
    }

    /// Current metrics
    public private(set) var metrics = Metrics()

    /// Callback for real-time updates
    public var onUpdate: (@Sendable (Metrics) -> Void)?

    /// Create a new metrics inspector
    /// - Parameters:
    ///   - identifier: Unique identifier (defaults to "AuthKit.Metrics")
    ///   - onUpdate: Optional callback for real-time metrics updates
    public init(
        identifier: String = "AuthKit.Metrics",
        onUpdate: (@Sendable (Metrics) -> Void)? = nil
    ) {
        self.identifier = identifier
        self.onUpdate = onUpdate
    }

    public func didReceive(
        response: HTTPURLResponse,
        data: Data,
        for request: URLRequest,
        duration: TimeInterval
    ) async {
        metrics.totalRequests += 1
        metrics.totalDuration += duration

        if (200...299).contains(response.statusCode) {
            metrics.successfulRequests += 1
        } else {
            metrics.failedRequests += 1
        }

        onUpdate?(metrics)
    }

    /// Reset all collected metrics
    public func reset() {
        metrics = Metrics()
    }

    /// Get a snapshot of current metrics
    public func snapshot() -> Metrics {
        return metrics
    }
}
