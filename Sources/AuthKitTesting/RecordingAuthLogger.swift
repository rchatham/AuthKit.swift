import AuthKit
import Foundation

/// An ``AuthLogger`` that keeps every message so a test can assert on what was logged.
public final class RecordingAuthLogger: AuthLogger, @unchecked Sendable {
    /// One recorded message.
    public struct Entry: Equatable, Sendable {
        public let level: AuthLogLevel
        public let category: String
        public let message: String
    }

    private let lock = NSLock()
    private var recorded: [Entry] = []

    public init() {}

    /// Every message recorded so far, oldest first.
    public var entries: [Entry] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    /// All recorded message text joined by newlines, for substring assertions.
    public var transcript: String {
        entries.map(\.message).joined(separator: "\n")
    }

    public func log(_ level: AuthLogLevel, category: String, message: String) {
        lock.lock()
        defer { lock.unlock() }
        recorded.append(Entry(level: level, category: category, message: message))
    }
}
