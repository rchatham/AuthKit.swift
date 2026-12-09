import Foundation

/// Backwards compatibility helpers for URLSession operations on iOS 13-14
@available(iOS 13.0, macOS 10.15, *)
extension URLSession {
    /// Perform a data request with iOS 13-14 compatibility
    /// - Parameter request: The URLRequest to perform
    /// - Returns: A tuple containing the response data and URLResponse
    func compatibleData(for request: URLRequest) async throws -> (Data, URLResponse) {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, watchOS 8.0, *) {
            return try await data(for: request)
        } else {
            // iOS 13-14 compatible implementation using continuations
            return try await withCheckedThrowingContinuation { continuation in
                let task = dataTask(with: request) { data, response, error in
                    if let error = error {
                        continuation.resume(throwing: error)
                        return
                    }

                    guard let data = data, let response = response else {
                        continuation.resume(throwing: URLError(.badServerResponse))
                        return
                    }

                    continuation.resume(returning: (data, response))
                }
                task.resume()
            }
        }
    }

    /// Perform an upload request with iOS 13-14 compatibility
    /// - Parameters:
    ///   - request: The URLRequest to perform
    ///   - bodyData: The data to upload
    /// - Returns: A tuple containing the response data and URLResponse
    func compatibleUpload(for request: URLRequest, from bodyData: Data) async throws -> (Data, URLResponse) {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, watchOS 8.0, *) {
            return try await upload(for: request, from: bodyData)
        } else {
            // iOS 13-14 compatible implementation using continuations
            return try await withCheckedThrowingContinuation { continuation in
                let task = uploadTask(with: request, from: bodyData) { data, response, error in
                    if let error = error {
                        continuation.resume(throwing: error)
                        return
                    }

                    guard let data = data, let response = response else {
                        continuation.resume(throwing: URLError(.badServerResponse))
                        return
                    }

                    continuation.resume(returning: (data, response))
                }
                task.resume()
            }
        }
    }

    /// Perform a download request with iOS 13-14 compatibility
    /// - Parameter request: The URLRequest to perform
    /// - Returns: A tuple containing the local file URL and URLResponse
    func compatibleDownload(for request: URLRequest) async throws -> (URL, URLResponse) {
        if #available(iOS 15.0, macOS 12.0, tvOS 15.0, watchOS 8.0, *) {
            return try await download(for: request)
        } else {
            // iOS 13-14 compatible implementation using continuations
            return try await withCheckedThrowingContinuation { continuation in
                let task = downloadTask(with: request) { url, response, error in
                    if let error = error {
                        continuation.resume(throwing: error)
                        return
                    }

                    guard let tempURL = url, let response = response else {
                        continuation.resume(throwing: URLError(.badServerResponse))
                        return
                    }

                    // Copy to a stable temp location since the original is deleted after callback
                    let destinationURL = FileManager.default.temporaryDirectory
                        .appendingPathComponent(UUID().uuidString)

                    do {
                        try FileManager.default.copyItem(at: tempURL, to: destinationURL)
                        continuation.resume(returning: (destinationURL, response))
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
                task.resume()
            }
        }
    }
}
