import Foundation
#if canImport(Security)
import Security
#endif

/// Generates cryptographically secure random tokens for authentication
public struct TokenGenerator: Sendable {
    public init() {}

    /// Generate a random hex string token
    /// - Parameter byteCount: Number of random bytes (default 32 = 64 hex chars)
    /// - Returns: Hex-encoded random string
    public func generateToken(byteCount: Int = 32) -> String {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        #if canImport(Security)
        _ = SecRandomCopyBytes(kSecRandomDefault, byteCount, &bytes)
        #else
        // Linux fallback
        for i in 0..<byteCount {
            bytes[i] = UInt8.random(in: 0...255)
        }
        #endif
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    /// Generate a refresh token (64 hex chars)
    public func generateRefreshToken() -> String {
        generateToken(byteCount: 32)
    }

    /// Generate an email verification token (64 hex chars)
    public func generateVerificationToken() -> String {
        generateToken(byteCount: 32)
    }

    /// Generate a password reset token (64 hex chars)
    public func generatePasswordResetToken() -> String {
        generateToken(byteCount: 32)
    }
}
