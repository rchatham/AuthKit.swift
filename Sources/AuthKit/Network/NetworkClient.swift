import Foundation

public protocol NetworkClient {
    func request<T: Codable>(
        url: URL,
        method: HTTPMethod,
        headers: [String: String]?,
        body: Data?
    ) async throws -> T
}

public class URLSessionNetworkClient: NetworkClient {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func request<T: Codable>(
        url: URL,
        method: HTTPMethod,
        headers: [String: String]? = nil,
        body: Data? = nil
    ) async throws -> T {
        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        request.httpBody = body

        if let headers = headers {
            for (key, value) in headers {
                request.setValue(value, forHTTPHeaderField: key)
            }
        }

        if body != nil && request.value(forHTTPHeaderField: "Content-Type") == nil {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        do {
            let (data, response) = try await session.compatibleData(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw AuthError.invalidResponse
            }

            switch httpResponse.statusCode {
            case 200...299:
                do {
                    return try JSONDecoder().decode(T.self, from: data)
                } catch {
                    throw AuthError.decodingError(error)
                }
            case 401:
                throw AuthError.unauthorized
            case 403:
                let errorMessage = String(data: data, encoding: .utf8)
                throw AuthError.forbidden(errorMessage)
            case 404:
                let errorMessage = String(data: data, encoding: .utf8)
                throw AuthError.notFound(errorMessage)
            case 409:
                let errorMessage = String(data: data, encoding: .utf8)
                throw AuthError.conflict(errorMessage)
            case 422:
                // Try to parse validation errors from response
                if let errorData = try? JSONDecoder().decode([String: [String]].self, from: data),
                   let errors = errorData["errors"] {
                    throw AuthError.unprocessableEntity(errors)
                }
                let errorMessage = String(data: data, encoding: .utf8)
                throw AuthError.unprocessableEntity([errorMessage ?? "Validation failed"])
            case 429:
                // Try to get Retry-After header
                let retryAfter = httpResponse.value(forHTTPHeaderField: "Retry-After")
                    .flatMap { TimeInterval($0) } ?? 60.0
                throw AuthError.rateLimited(retryAfter: retryAfter)
            case 400...499:
                let errorMessage = String(data: data, encoding: .utf8)
                throw AuthError.serverError(httpResponse.statusCode, errorMessage)
            case 500...599:
                let errorMessage = String(data: data, encoding: .utf8)
                throw AuthError.serverError(httpResponse.statusCode, errorMessage)
            default:
                throw AuthError.invalidResponse
            }
        } catch let error as AuthError {
            throw error
        } catch {
            throw AuthError.networkError(error)
        }
    }
}

