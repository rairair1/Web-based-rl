import Foundation
import Security

/// Small string store in the iOS Keychain, partitioned by web origin. The web
/// page keeps the player's Jagex session here instead of in web storage.
/// Items never leave this device: they are excluded from iCloud Keychain and
/// from backups restored to other devices.
enum KeychainStore {
    private static let service = "RuneLiteWeb.storage"

    private static func account(origin: String, key: String) -> String {
        origin + "\n" + key
    }

    private static func query(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    static func set(_ value: String, key: String, origin: String) {
        let item = query(account: account(origin: origin, key: key))
        let data = Data(value.utf8)
        let status = SecItemUpdate(item as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var add = item
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(add as CFDictionary, nil)
        }
    }

    static func remove(key: String, origin: String) {
        SecItemDelete(query(account: account(origin: origin, key: key)) as CFDictionary)
    }

    /// Every key and value saved for this origin.
    static func all(origin: String) -> [String: String] {
        var values: [String: String] = [:]
        for account in accounts(origin: origin) {
            var item = query(account: account)
            item[kSecReturnData as String] = true
            item[kSecMatchLimit as String] = kSecMatchLimitOne
            var result: CFTypeRef?
            guard SecItemCopyMatching(item as CFDictionary, &result) == errSecSuccess,
                  let data = result as? Data,
                  let value = String(data: data, encoding: .utf8)
            else { continue }
            values[String(account.dropFirst(origin.count + 1))] = value
        }
        return values
    }

    static func removeAll(origin: String) {
        for account in accounts(origin: origin) {
            SecItemDelete(query(account: account) as CFDictionary)
        }
    }

    private static func accounts(origin: String) -> [String] {
        let search: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(search as CFDictionary, &result) == errSecSuccess,
              let items = result as? [[String: Any]]
        else { return [] }
        let prefix = origin + "\n"
        return items.compactMap { $0[kSecAttrAccount as String] as? String }.filter { $0.hasPrefix(prefix) }
    }
}
