import Foundation
import Security

/// 系統鑰匙圈（Keychain）安全存取封裝，取代 UserDefaults 明文儲存敏感金鑰
public enum KeychainStore {
    private static let serviceName = "local.codex.batterylogger.gemini"
    public static let defaultAccount = "geminiApiKey"
    private static let legacyUserDefaultsKey = "geminiApiKey"

    /// 首次啟動時自動將舊版 UserDefaults 明文 API Key 遷移至 Keychain 並清除明文
    public static func migrateFromUserDefaultsIfNeeded() {
        if let legacyKey = UserDefaults.standard.string(forKey: legacyUserDefaultsKey) {
            let trimmed = legacyKey.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                _ = saveKey(trimmed)
            }
            UserDefaults.standard.removeObject(forKey: legacyUserDefaultsKey)
            UserDefaults.standard.synchronize()
        }
    }

    /// 讀取儲存在 Keychain 的金鑰
    public static func readKey(account: String = defaultAccount) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let str = String(data: data, encoding: .utf8) else {
            return nil
        }
        return str
    }

    /// 將金鑰安全寫入或更新至 Keychain
    @discardableResult
    public static func saveKey(_ key: String, account: String = defaultAccount) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        UserDefaults.standard.removeObject(forKey: legacyUserDefaultsKey)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else {
            return deleteKey(account: account)
        }

        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: account
        ]

        let attributesToUpdate: [String: Any] = [
            kSecValueData as String: data
        ]

        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, attributesToUpdate as CFDictionary)
        if updateStatus == errSecSuccess {
            return true
        }

        var addQuery = baseQuery
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        return addStatus == errSecSuccess
    }

    /// 從 Keychain 移除金鑰
    @discardableResult
    public static func deleteKey(account: String = defaultAccount) -> Bool {
        UserDefaults.standard.removeObject(forKey: legacyUserDefaultsKey)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}
