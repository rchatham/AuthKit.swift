import Foundation

/// Enhanced network client with retry logic and improved error handling
public class ResilientNetworkClient: NetworkClient {
    private let session: URLSession
    private let maxRetries: Int
    private let retryDelay: TimeInterval
    private let logger: NetworkLogger

    public init(
        session: URLSession = .shared,
        maxRetries: Int = 3,
        retryDelay: TimeInterval = 2.0,
        logger: NetworkLogger = DebugNetworkLogger()
    ) {
        self.session = session
        self.maxRetries = maxRetries
        self.retryDelay = retryDelay
        self.logger = logger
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

        // Set headers
        if let headers = headers {
            for (key, value) in headers {
                request.setValue(value, forHTTPHeaderField: key)
            }
        }

        // Set Content-Type for requests with body
        if body != nil && request.value(forHTTPHeaderField: "Content-Type") == nil {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        // Log the request
        logger.logRequest(request)

        var lastError: Error?

        // Retry loop
        for attempt in 0...maxRetries {
            do {
                let (data, response) = try await session.data(for: request)

                guard let httpResponse = response as? HTTPURLResponse else {
                    let error = AuthError.invalidResponse
                    logger.logResponse(response, data: data, error: error)
                    throw error
                }

                // Handle different status codes
                switch httpResponse.statusCode {
                case 200...299:
                    // Success - decode and return
                    logger.logResponse(response, data: data, error: nil)
                    return try decodeResponse(data: data)

                case 401:
                    let error = AuthError.unauthorized
                    logger.logResponse(response, data: data, error: error)
                    throw error

                case 422:
                    // Parse validation errors if possible
                    let error =
                        parseValidationError(data: data)
                        ?? AuthError.serverError(422, "Validation failed")
                    logger.logResponse(response, data: data, error: error)
                    throw error

                case 423:
                    // Account locked
                    let unlockTime = parseUnlockTime(data: data)
                    let error = AuthError.accountLocked(unlockTime: unlockTime)
                    logger.logResponse(response, data: data, error: error)
                    throw error

                case 429:
                    // Rate limited
                    let retryAfter = parseRetryAfter(response: httpResponse, data: data)
                    let error = AuthError.rateLimited(retryAfter: retryAfter)
                    logger.logResponse(response, data: data, error: error)

                    // For rate limiting, wait and retry if we have attempts left
                    if attempt < maxRetries {
                        lastError = error
                        try await Task.sleep(nanoseconds: UInt64(retryAfter * 1_000_000_000))
                        continue
                    } else {
                        throw error
                    }

                case 500...599:
                    // Server error - retry if possible
                    let errorMessage = String(data: data, encoding: .utf8)
                    let error = AuthError.serverError(httpResponse.statusCode, errorMessage)
                    logger.logResponse(response, data: data, error: error)

                    if attempt < maxRetries {
                        lastError = error
                        try await Task.sleep(nanoseconds: UInt64(retryDelay * 1_000_000_000))
                        continue
                    } else {
                        throw error
                    }

                default:
                    // Other client errors
                    let errorMessage = String(data: data, encoding: .utf8)
                    let error = AuthError.serverError(httpResponse.statusCode, errorMessage)
                    logger.logResponse(response, data: data, error: error)
                    throw error
                }

            } catch let error as AuthError {
                // Re-throw AuthErrors immediately (don't retry)
                throw error
            } catch {
                // Network errors - retry if possible
                let authError = AuthError.networkError(error)
                logger.logResponse(URLResponse(), data: nil, error: authError)

                if attempt < maxRetries {
                    lastError = authError
                    try await Task.sleep(nanoseconds: UInt64(retryDelay * 1_000_000_000))
                    continue
                } else {
                    throw authError
                }
            }
        }

        // If we get here, all retries failed
        throw lastError
            ?? AuthError.unknown(
                NSError(
                    domain: "AuthKit", code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "All retry attempts failed"]))
    }

    // MARK: - Private Helper Methods

    private func decodeResponse<T: Codable>(data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw AuthError.decodingError(error)
        }
    }

    private func parseValidationError(data: Data) -> AuthError? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        // Try to extract validation errors from common formats
        if let errors = json["errors"] as? [String] {
            return AuthError.validationError(errors)
        } else if let error = json["error"] as? String {
            return AuthError.validationError([error])
        } else if let message = json["message"] as? String {
            return AuthError.validationError([message])
        }

        return nil
    }

    private func parseUnlockTime(data: Data) -> Date? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let unlockTimeString = json["unlock_time"] as? String
        else {
            return nil
        }

        let formatter = ISO8601DateFormatter()
        return formatter.date(from: unlockTimeString)
    }

    private func parseRetryAfter(response: HTTPURLResponse, data: Data) -> TimeInterval {
        // Check Retry-After header first
        if let retryAfterHeader = response.value(forHTTPHeaderField: "Retry-After"),
            let retryAfter = TimeInterval(retryAfterHeader) {
            return retryAfter
        }

        // Check response body
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let retryAfter = json["retry_after"] as? TimeInterval {
            return retryAfter
        }

        // Default retry delay
        return retryDelay
    }
}

