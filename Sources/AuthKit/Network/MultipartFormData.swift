import Foundation

/// Builder for multipart/form-data requests
///
/// Use this struct to construct multipart form data for file uploads and form submissions.
///
/// Example usage:
/// ```swift
/// var multipart = MultipartFormData()
/// multipart.append("John Doe", name: "username")
/// multipart.appendFile(imageData, name: "avatar", filename: "profile.jpg", mimeType: "image/jpeg")
///
/// let (data, response) = try await session.uploadMultipart(to: url, multipart: multipart)
/// ```
public struct MultipartFormData {
    private var parts: [Part] = []

    /// The boundary string used to separate parts
    public let boundary: String

    private struct Part {
        let name: String
        let data: Data
        let filename: String?
        let mimeType: String?
    }

    /// Create a new MultipartFormData builder
    /// - Parameter boundary: Custom boundary string (defaults to a UUID-based boundary)
    public init(boundary: String = "AuthKit-\(UUID().uuidString)") {
        self.boundary = boundary
    }

    /// Add data with optional filename and MIME type
    /// - Parameters:
    ///   - data: The data to add
    ///   - name: The field name
    ///   - filename: Optional filename for file uploads
    ///   - mimeType: Optional MIME type (e.g., "image/jpeg", "application/pdf")
    public mutating func append(
        _ data: Data,
        name: String,
        filename: String? = nil,
        mimeType: String? = nil
    ) {
        parts.append(Part(name: name, data: data, filename: filename, mimeType: mimeType))
    }

    /// Add a string value as a form field
    /// - Parameters:
    ///   - string: The string value
    ///   - name: The field name
    public mutating func append(_ string: String, name: String) {
        if let data = string.data(using: .utf8) {
            parts.append(Part(name: name, data: data, filename: nil, mimeType: nil))
        }
    }

    /// Add file data with filename and MIME type
    /// - Parameters:
    ///   - data: The file data
    ///   - name: The field name
    ///   - filename: The filename to send
    ///   - mimeType: The MIME type (defaults to "application/octet-stream")
    public mutating func appendFile(
        _ data: Data,
        name: String,
        filename: String,
        mimeType: String = "application/octet-stream"
    ) {
        parts.append(Part(name: name, data: data, filename: filename, mimeType: mimeType))
    }

    /// The Content-Type header value for this multipart data
    ///
    /// Use this when setting the request's Content-Type header:
    /// ```swift
    /// request.setValue(multipart.contentType, forHTTPHeaderField: "Content-Type")
    /// ```
    public var contentType: String {
        "multipart/form-data; boundary=\(boundary)"
    }

    /// The number of parts in this multipart form
    public var count: Int {
        parts.count
    }

    /// Whether the multipart form is empty
    public var isEmpty: Bool {
        parts.isEmpty
    }

    /// Encode all parts into the final multipart body data
    /// - Returns: The encoded multipart form data ready to send
    public func encode() -> Data {
        var body = Data()

        for part in parts {
            // Boundary
            body.append("--\(boundary)\r\n".data(using: .utf8)!)

            // Content-Disposition header
            var disposition = "Content-Disposition: form-data; name=\"\(part.name)\""
            if let filename = part.filename {
                disposition += "; filename=\"\(filename)\""
            }
            body.append("\(disposition)\r\n".data(using: .utf8)!)

            // Content-Type header (if provided)
            if let mimeType = part.mimeType {
                body.append("Content-Type: \(mimeType)\r\n".data(using: .utf8)!)
            }

            // Empty line before data
            body.append("\r\n".data(using: .utf8)!)

            // Part data
            body.append(part.data)

            // Line break after data
            body.append("\r\n".data(using: .utf8)!)
        }

        // Final boundary
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)

        return body
    }
}
