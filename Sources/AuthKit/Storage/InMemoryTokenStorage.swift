import Foundation

/// A process-local ``TokenStorage`` that keeps the token in memory only.
///
/// Use it for ephemeral sessions, SwiftUI previews and tests that must never
/// touch the Keychain or `UserDefaults`. Each operation is counted, and any
/// operation can be made to fail so callers can exercise storage-failure paths.
///
/// ```swift
/// let storage = InMemoryTokenStorage(token: savedToken)
/// await storage.setFailure(AuthError.noToken, for: .delete)
/// let manager = AuthManager(client: client, storage: storage)
/// ```
public actor InMemoryTokenStorage: TokenStorage {
    /// A storage operation that can be counted or made to fail.
    public enum Operation: Hashable, Sendable {
        case store
        case retrieve
        case delete
    }

    /// The token currently held, if any.
    public private(set) var token: AuthToken?
    /// The number of ``store(_:)`` calls, including failed ones.
    public private(set) var storeCount = 0
    /// The number of ``retrieve()`` calls, including failed ones.
    public private(set) var retrieveCount = 0
    /// The number of ``delete()`` calls, including failed ones.
    public private(set) var deleteCount = 0

    private var failures: [Operation: any Error] = [:]

    /// Creates storage that starts out holding `token`.
    public init(token: AuthToken? = nil) {
        self.token = token
    }

    /// Makes every later call to `operation` throw `error`, or clears the failure when `error` is nil.
    ///
    /// A failing operation leaves the stored token unchanged.
    public func setFailure(_ error: (any Error)?, for operation: Operation) {
        failures[operation] = error
    }

    public func store(_ token: AuthToken) async throws {
        storeCount += 1
        if let failure = failures[.store] { throw failure }
        self.token = token
    }

    public func retrieve() async throws -> AuthToken? {
        retrieveCount += 1
        if let failure = failures[.retrieve] { throw failure }
        return token
    }

    public func delete() async throws {
        deleteCount += 1
        if let failure = failures[.delete] { throw failure }
        token = nil
    }
}
