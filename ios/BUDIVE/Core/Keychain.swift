import Foundation
import Security

/// Keys and the PC code stay in this device's Keychain. They never sync and never go into backups of other devices.
enum Keychain {
    private static let service = "BUDIVE"

    private static func query(_ name: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: name]
    }

    static func read(_ name: String) -> Data? {
        var q = query(name)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        return SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess ? result as? Data : nil
    }

    @discardableResult
    static func write(_ name: String, _ data: Data?) -> Bool {
        SecItemDelete(query(name) as CFDictionary)
        guard let data, !data.isEmpty else { return true }
        var q = query(name)
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    static func string(_ name: String) -> String { read(name).flatMap { String(data: $0, encoding: .utf8) } ?? "" }
}
