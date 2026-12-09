import SwiftUI
import AuthKit

public struct AuthKitUI {
    public static let version = AuthKit.version
}

public enum AuthCompletionBehavior {
    case showDashboard
    case dismissModal
    case custom(() -> AnyView)
    
    public static func customView<Content: View>(@ViewBuilder content: @escaping () -> Content) -> AuthCompletionBehavior {
        return .custom({ AnyView(content()) })
    }
}

public struct AuthUIConfiguration {
    public let appTitle: String
    public let primaryColor: Color
    public let logoSystemName: String
    public let showTokenInfo: Bool
    public let startsWithRegister: Bool
    public let completionBehavior: AuthCompletionBehavior
    public let isModal: Bool
    /// The rules new passwords and registrations must meet before a form submits.
    public let credentialPolicy: CredentialPolicy
    
    public init(
        appTitle: String = "AuthKit",
        primaryColor: Color = .blue,
        logoSystemName: String = "lock.shield",
        showTokenInfo: Bool = true,
        startsWithRegister: Bool = false,
        completionBehavior: AuthCompletionBehavior = .showDashboard,
        isModal: Bool = false,
        credentialPolicy: CredentialPolicy = .vaporServer
    ) {
        self.appTitle = appTitle
        self.primaryColor = primaryColor
        self.logoSystemName = logoSystemName
        self.showTokenInfo = showTokenInfo
        self.startsWithRegister = startsWithRegister
        self.completionBehavior = completionBehavior
        self.isModal = isModal
        self.credentialPolicy = credentialPolicy
    }
    
    public static let `default` = AuthUIConfiguration()
}