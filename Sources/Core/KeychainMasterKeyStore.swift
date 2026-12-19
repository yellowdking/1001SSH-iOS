import Foundation
import Security

final class KeychainMasterKeyStore: @unchecked Sendable {
    static let shared = KeychainMasterKeyStore()

    private let service = "com.ssh1001.ios.keychain"
    private let deviceKeyAccount = "vault.device.key.v1"
    private let legacyBiometricPasswordAccount = "vault.master.biometric.v1"
    private let lock = NSLock()
    private var ephemeralSimulatorKey: Data?

    private init() {}

    func loadOrCreateDeviceKeyHex() throws -> String {
        let keyData = try loadOrCreateDeviceKeyData()
        return keyData.map { String(format: "%02x", $0) }.joined()
    }

    func loadOrCreateDeviceKeyData() throws -> Data {
        lock.lock()
        defer { lock.unlock() }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: deviceKeyAccount,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any,
            kSecReturnData as String: kCFBooleanTrue as Any,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecSuccess, let data = item as? Data, data.count == 32 {
            return data
        }

        if status == errSecMissingEntitlement {
            return try fallbackUnsignedSimulatorKeyLocked()
        }

        if status != errSecItemNotFound && status != errSecSuccess {
            throw NSError(
                domain: "KeychainMasterKeyStore",
                code: Int(status),
                userInfo: [NSLocalizedDescriptionKey: "读取密钥链失败 (\(status))"]
            )
        }

        var randomBytes = [UInt8](repeating: 0, count: 32)
        let rngStatus = SecRandomCopyBytes(kSecRandomDefault, 32, &randomBytes)
        guard rngStatus == errSecSuccess else {
            throw NSError(
                domain: "KeychainMasterKeyStore",
                code: Int(rngStatus),
                userInfo: [NSLocalizedDescriptionKey: "生成随机密钥失败"]
            )
        }
        let freshKey = Data(randomBytes)
        for i in randomBytes.indices { randomBytes[i] = 0 }

        if status == errSecSuccess {
            let deleteQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: deviceKeyAccount,
                kSecAttrSynchronizable as String: kCFBooleanFalse as Any
            ]
            SecItemDelete(deleteQuery as CFDictionary)
        }

        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: deviceKeyAccount,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any,
            kSecValueData as String: freshKey
        ]

        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        if addStatus == errSecMissingEntitlement {
            ephemeralSimulatorKey = freshKey
            return freshKey
        }
        if addStatus == errSecDuplicateItem {
            var retryItem: CFTypeRef?
            if SecItemCopyMatching(query as CFDictionary, &retryItem) == errSecSuccess,
               let retryData = retryItem as? Data,
               retryData.count == 32 {
                return retryData
            }
        }
        guard addStatus == errSecSuccess else {
            throw NSError(
                domain: "KeychainMasterKeyStore",
                code: Int(addStatus),
                userInfo: [NSLocalizedDescriptionKey: "保存密钥链失败 (\(addStatus))"]
            )
        }
        return freshKey
    }

    func resetDeviceKey() {
        lock.lock()
        defer { lock.unlock() }
        ephemeralSimulatorKey = nil
        let deleteQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: deviceKeyAccount,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any
        ]
        SecItemDelete(deleteQuery as CFDictionary)
        clearLegacyBiometricItemLocked()
    }

    func clearLegacyBiometricItem() {
        lock.lock()
        defer { lock.unlock() }
        clearLegacyBiometricItemLocked()
    }

    private func clearLegacyBiometricItemLocked() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: legacyBiometricPasswordAccount,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any
        ]
        SecItemDelete(query as CFDictionary)
    }

    private func fallbackUnsignedSimulatorKeyLocked() throws -> Data {
        #if targetEnvironment(simulator)
        if let existing = ephemeralSimulatorKey, existing.count == 32 {
            return existing
        }
        var bytes = [UInt8](repeating: 0, count: 32)
        defer { for i in bytes.indices { bytes[i] = 0 } }
        let st = SecRandomCopyBytes(kSecRandomDefault, 32, &bytes)
        guard st == errSecSuccess else {
            throw NSError(
                domain: "KeychainMasterKeyStore",
                code: Int(st),
                userInfo: [NSLocalizedDescriptionKey: "生成随机密钥失败"]
            )
        }
        let data = Data(bytes)
        ephemeralSimulatorKey = data
        return data
        #else
        throw NSError(
            domain: "KeychainMasterKeyStore",
            code: Int(errSecMissingEntitlement),
            userInfo: [NSLocalizedDescriptionKey: "应用签名缺少密钥链权限"]
        )
        #endif
    }
}
