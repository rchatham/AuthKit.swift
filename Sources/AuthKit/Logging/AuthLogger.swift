import Foundation
#if canImport(os)
import os
#endif

/// How important a log message is.
public enum AuthLogLevel: Int, Sendable, Comparable, CaseIterable {
    /// Step-by-step detail useful while debugging.
    case debug
    /// A notable event in normal operation.
    case info
    /// Something failed.
    case error

    public static func < (lhs: AuthLogLevel, rhs: AuthLogLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// A destination for AuthKit's diagnostic messages.
///
/// AuthKit redacts before it logs: messages never contain tokens, passwords,
/// email addresses or raw error descriptions, only operation names and error
/// types. Request and response dumps pass through ``AuthLogRedactor`` first.
/// A logger can therefore record messages as they are.
public protocol AuthLogger: Sendable {
    /// Records one message.
    /// - Parameters:
    ///   - level: The importance of the message.
    ///   - category: The AuthKit area that produced it, such as `"manager"` or `"network"`.
    ///   - message: The already-redacted text.
    func log(_ level: AuthLogLevel, category: String, message: String)
}

/// Logs to the unified logging system where it exists, and nowhere otherwise.
///
/// On Apple platforms messages go to `os_log` under ``subsystem``. On platforms
/// without the `os` module the logger is silent.
public struct SystemAuthLogger: AuthLogger {
    /// The unified-logging subsystem messages are recorded under.
    public let subsystem: String

    /// Creates a logger that records under `subsystem`.
    public init(subsystem: String = "AuthKit") {
        self.subsystem = subsystem
    }

    public func log(_ level: AuthLogLevel, category: String, message: String) {
        #if canImport(os)
        let type: OSLogType
        switch level {
        case .debug: type = .debug
        case .info: type = .info
        case .error: type = .error
        }
        os_log("%{public}@", log: OSLog(subsystem: subsystem, category: category), type: type, message)
        #endif
    }
}

/// Discards every message.
public struct SilentAuthLogger: AuthLogger {
    public init() {}

    public func log(_ level: AuthLogLevel, category: String, message: String) {}
}
