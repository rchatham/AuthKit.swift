import Foundation
import Security

public protocol TokenStorage {
    func store(_ token: AuthToken) async throws
    func retrieve() async throws -> AuthToken?
    func delete() async throws
}

public class KeychainTokenStorage: TokenStorage {
    private let service: String
    private let account: String

    public init(service: String = "AuthKit", account: String = "default") {
        self.service = service
        self.account = account
    }

    public func store(_ token: AuthToken) async throws {
        let data = try JSONEncoder().encode(token)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
        ]

        let status = SecItemAdd(query as CFDictionary, nil)

        if status == errSecDuplicateItem {
            let updateQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: account,
            ]

            let updateAttributes: [String: Any] = [
                kSecValueData as String: data
            ]

            let updateStatus = SecItemUpdate(
                updateQuery as CFDictionary, updateAttributes as CFDictionary)

            if updateStatus != errSecSuccess {
                throw AuthError.unknown(KeychainError.updateFailed(updateStatus))
            }
        } else if status != errSecSuccess {
            throw AuthError.unknown(KeychainError.storeFailed(status))
        }
    }

    public func retrieve() async throws -> AuthToken? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        if status == errSecItemNotFound {
            return nil
        }

        guard status == errSecSuccess,
            let data = result as? Data
        else {
            throw AuthError.unknown(KeychainError.retrieveFailed(status))
        }

        do {
            return try JSONDecoder().decode(AuthToken.self, from: data)
        } catch {
            throw AuthError.decodingError(error)
        }
    }

    public func delete() async throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]

        let status = SecItemDelete(query as CFDictionary)

        if status != errSecSuccess && status != errSecItemNotFound {
            throw AuthError.unknown(KeychainError.deleteFailed(status))
        }
    }
}

public class UserDefaultsTokenStorage: TokenStorage {
    private let key: String

    public init(key: String = "AuthKit.token") {
        self.key = key
    }

    public func store(_ token: AuthToken) async throws {
        let data = try JSONEncoder().encode(token)
        UserDefaults.standard.set(data, forKey: key)
    }

    public func retrieve() async throws -> AuthToken? {
        guard let data = UserDefaults.standard.data(forKey: key) else {
            return nil
        }

        do {
            return try JSONDecoder().decode(AuthToken.self, from: data)
        } catch {
            throw AuthError.decodingError(error)
        }
    }

    public func delete() async throws {
        UserDefaults.standard.removeObject(forKey: key)
    }
}

private enum KeychainError: Error {
    case storeFailed(OSStatus)
    case updateFailed(OSStatus)
    case retrieveFailed(OSStatus)
    case deleteFailed(OSStatus)
}

