import Foundation

public struct AuthKit {
    public static let shared = AuthKit()

    /// The AuthKit release this build belongs to. AuthKitUI reports the same value.
    public static let version = "0.3.1"

    private init() {}

    public func version() -> String {
        return Self.version
    }
}
