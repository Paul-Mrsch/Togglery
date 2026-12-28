import Foundation
import Security
import ToggleryCore

/// Keeps one access token for each server address, so that a token is never sent to another server.
protocol TokenStore: Sendable {
    func token(for address: String) async -> String?
    func save(_ token: String, for address: String) async throws
    func delete(for address: String) async
}

/// The user's Keychain. Nonisolated: macOS may ask the user something, which must not block the app.
struct KeychainTokens: TokenStore {
    var service = "\(HelperInfo.appIdentifier).home-assistant"

    private func query(_ address: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: address]
    }

    @concurrent func token(for address: String) async -> String? {
        var query = query(address)
        query[kSecReturnData] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @concurrent func save(_ token: String, for address: String) async throws {
        let value = [kSecValueData: Data(token.utf8)]
        var status = SecItemUpdate(query(address) as CFDictionary, value as CFDictionary)
        if status == errSecItemNotFound {
            var item = query(address).merging(value) { $1 }
            item[kSecAttrLabel] = "Togglery – Home Assistant"
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else {
            throw SwitchTokenError(reason: SecCopyErrorMessageString(status, nil) as String? ?? "\(status)")
        }
    }

    @concurrent func delete(for address: String) async { SecItemDelete(query(address) as CFDictionary) }
}

struct SwitchTokenError: LocalizedError {
    let reason: String
    var errorDescription: String? { L("The token could not be saved in the Keychain: %@", reason) }
}
