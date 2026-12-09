import AuthKit
import Foundation

/// A ``NetworkClient`` fake that records each request and replays queued responses.
///
/// Responses are consumed in order. A request made when the queue is empty throws
/// ``AuthError/invalidResponse``, so an unexpected extra request fails the test.
///
/// ```swift
/// let network = RecordingNetworkClient()
/// network.enqueue(json: #"{"access_token":"abc"}"#)
/// let client = AuthClient(config: config, networkClient: network)
/// _ = try await client.login(credentials: credentials)
/// XCTAssertEqual(network.requests.first?.url.path, "/auth/login")
/// ```
public final class RecordingNetworkClient: NetworkClient, @unchecked Sendable {
    /// One request made through the client.
    public struct Request: Equatable, Sendable {
        public let url: URL
        public let method: HTTPMethod
        public let headers: [String: String]
        public let body: Data?

        /// The request body parsed as a JSON object, or nil if there is no body or it is not an object.
        public var jsonBody: [String: Any]? {
            guard let body, let object = try? JSONSerialization.jsonObject(with: body) else { return nil }
            return object as? [String: Any]
        }
    }

    /// A queued reply to one request.
    public enum Response: Sendable {
        /// A 2xx reply whose body is decoded into the requested type.
        case json(Data)
        /// An error thrown in place of a reply, as a real client maps a failed status.
        case failure(AuthError)
    }

    private let lock = NSLock()
    private var recorded: [Request] = []
    private var queue: [Response] = []

    public init() {}

    /// Every request made so far, oldest first.
    public var requests: [Request] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    /// Queues a reply for the next unanswered request.
    public func enqueue(_ response: Response) {
        lock.lock()
        defer { lock.unlock() }
        queue.append(response)
    }

    /// Queues a 2xx reply with the given JSON text as its body.
    public func enqueue(json: String) {
        enqueue(.json(Data(json.utf8)))
    }

    /// Queues an error for the next unanswered request.
    public func enqueue(failure: AuthError) {
        enqueue(.failure(failure))
    }

    public func request<T: Codable>(
        url: URL,
        method: HTTPMethod,
        headers: [String: String]?,
        body: Data?
    ) async throws -> T {
        switch record(Request(url: url, method: method, headers: headers ?? [:], body: body)) {
        case .none:
            throw AuthError.invalidResponse
        case .failure(let error):
            throw error
        case .json(let data):
            do {
                return try JSONDecoder().decode(T.self, from: data)
            } catch {
                throw AuthError.decodingError(error)
            }
        }
    }

    private func record(_ request: Request) -> Response? {
        lock.lock()
        defer { lock.unlock() }
        recorded.append(request)
        return queue.isEmpty ? nil : queue.removeFirst()
    }
}
