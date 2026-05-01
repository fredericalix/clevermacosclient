import Foundation
import Security

public nonisolated struct OAuthCredentials: Codable, Sendable, Equatable {
    public let token: String
    public let secret: String

    public init(token: String, secret: String) {
        self.token = token
        self.secret = secret
    }
}

public enum CCKeychainError: Error, Sendable, Equatable {
    case encodingFailed
    case decodingFailed
    case statusFailed(OSStatus)
}

// Stores OAuth 1.0a tokens in login.keychain. Sandbox-isolated by bundle id,
// so no access group is needed. We deliberately do NOT pass
// `kSecUseDataProtectionKeychain: true` because that opts into the data-
// protection keychain, which on sandboxed macOS requires the
// `keychain-access-groups` entitlement (verified on macOS 26.4: SecItemAdd
// fails with status -34018 errSecMissingEntitlement otherwise). login.keychain
// gives us per-app isolation under the sandbox container, which is what we
// want.
nonisolated final class CCKeychainManager: Sendable {

    private enum Keys {
        static let credentials = "cc_cli_credentials"
        static let service = "com.fredalix.faxflow.Clever-macOS--Client.credentials"
    }

    init() {}

    func saveCredentials(_ credentials: OAuthCredentials) throws {
        guard let data = try? JSONEncoder().encode(credentials) else {
            throw CCKeychainError.encodingFailed
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Keys.service,
            kSecAttrAccount as String: Keys.credentials,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]

        SecItemDelete(query as CFDictionary)
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw CCKeychainError.statusFailed(status)
        }
    }

    func loadCredentials() throws -> OAuthCredentials? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Keys.service,
            kSecAttrAccount as String: Keys.credentials,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else {
            throw CCKeychainError.statusFailed(status)
        }
        guard let data = result as? Data else {
            throw CCKeychainError.decodingFailed
        }
        do {
            return try JSONDecoder().decode(OAuthCredentials.self, from: data)
        } catch {
            throw CCKeychainError.decodingFailed
        }
    }

    func deleteCredentials() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Keys.service,
            kSecAttrAccount as String: Keys.credentials,
        ]
        SecItemDelete(query as CFDictionary)
    }

    var hasStoredCredentials: Bool {
        (try? loadCredentials()) != nil
    }
}
