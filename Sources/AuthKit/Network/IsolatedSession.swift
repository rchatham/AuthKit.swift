import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

extension URLSessionConfiguration {
    /// A fresh ephemeral configuration that shares no state with the rest of the process.
    ///
    /// It keeps no cache, sends and stores no cookies, and has no credential
    /// storage, so auth traffic can never pick up or leave behind ambient state
    /// from `URLSession.shared` or another account. Each call returns a new
    /// object, because `URLSessionConfiguration` is a mutable reference type.
    public static func authKitIsolated() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        return configuration
    }
}

extension URLSessionNetworkClient {
    /// A client backed by its own session built from ``Foundation/URLSessionConfiguration/authKitIsolated()``.
    public static func isolated() -> URLSessionNetworkClient {
        URLSessionNetworkClient(session: URLSession(configuration: .authKitIsolated()))
    }
}
