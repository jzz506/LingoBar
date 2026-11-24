import Foundation
import Security

public enum KeychainError: Error, Equatable, Sendable {
    case osStatus(OSStatus)
    case invalidData
}

extension KeychainError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case let .osStatus(status):
            return "Keychain operation failed (OSStatus \(status))"
        case .invalidData:
            return "Keychain item contains invalid UTF-8 data"
        }
    }
}

/// Generic-password storage for provider API keys.
///
/// The service is injectable so tests can use a dedicated service and never touch
/// production credentials. Errors expose only OSStatus values, never item data.
public struct KeychainStore: Sendable {
    public static let productionService = "com.lingobar.LingoBar"

    public let service: String

    public init(service: String = KeychainStore.productionService) {
        self.service = service
    }

    /// Account naming convention: `provider:<providerID>:apiKey`.
    public static func account(providerID: String) -> String {
        "provider:\(providerID):apiKey"
    }

    /// Adds or replaces an item.
    public func set(_ secret: String, account: String) throws {
        let data = Data(secret.utf8)
        var query = baseQuery(account: account)
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        query[kSecAttrSynchronizable as String] = false

        let status = SecItemAdd(query as CFDictionary, nil)
        if status == errSecDuplicateItem {
            try update(secret, account: account)
        } else if status != errSecSuccess {
            throw KeychainError.osStatus(status)
        }
    }

    /// Returns `nil` when the item does not exist.
    public func get(account: String) throws -> String? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess else {
            throw KeychainError.osStatus(status)
        }
        guard let data = result as? Data,
              let secret = String(data: data, encoding: .utf8) else {
            throw KeychainError.invalidData
        }
        return secret
    }

    /// Updates an existing item. Throws `errSecItemNotFound` if it is absent.
    public func update(_ secret: String, account: String) throws {
        let attributes: [String: Any] = [
            kSecValueData as String: Data(secret.utf8)
        ]
        let status = SecItemUpdate(
            baseQuery(account: account) as CFDictionary,
            attributes as CFDictionary
        )
        guard status == errSecSuccess else {
            throw KeychainError.osStatus(status)
        }
    }

    /// Deletes an item. Throws `errSecItemNotFound` if it is absent.
    public func delete(account: String) throws {
        let status = SecItemDelete(baseQuery(account: account) as CFDictionary)
        guard status == errSecSuccess else {
            throw KeychainError.osStatus(status)
        }
    }

    private func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: false
        ]
    }
}