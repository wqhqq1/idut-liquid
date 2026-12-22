import Foundation
import Security

/// 登录凭据只存在本机钥匙串：不进 iCloud，不进备份，也不写进普通文件。
/// 钥匙串写不进去时（个别预览环境会这样）只留在内存里，关掉应用就没了。
final class KeychainStore: CredentialStore, @unchecked Sendable {
    private let service = "idut.liquid.credentials"
    private let lock = NSLock()
    private var fallback: [String: Data] = [:]

    func loadSession() -> SchoolSession? { load("session") }
    func saveSession(_ session: SchoolSession?) { save(session, "session") }
    func loadCredentials() -> Credentials? { load("credentials") }
    func saveCredentials(_ credentials: Credentials?) { save(credentials, "credentials") }

    private func query(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    private func load<Value: Decodable>(_ account: String) -> Value? {
        var request = query(account)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        let data = status == errSecSuccess ? item as? Data : lock.withLock { fallback[account] }
        return data.flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    private func save<Value: Encodable>(_ value: Value?, _ account: String) {
        SecItemDelete(query(account) as CFDictionary)
        lock.withLock { fallback[account] = nil }
        guard let value, let data = try? JSONEncoder().encode(value) else { return }
        var request = query(account)
        request[kSecValueData as String] = data
        request[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        if SecItemAdd(request as CFDictionary, nil) != errSecSuccess {
            lock.withLock { fallback[account] = data }
        }
    }
}

/// 用学校登录接口的公钥加密密码。公钥是公开的，内置在官方客户端里。
struct SchoolEncryptor: PasswordEncryptor {
    private static let publicKey = "MIGJAoGBALnpZ1QFo2XDiFJaqZxwweT/W7UvgoZyHrR7DIHRN0sPzSE1+6g/x11e/5CXl17l+YyuUehf359KUKw7snT99w"
        + "OXYaOmCmAFPXB0Q8GKziwaYAbMAn6msgnGNdWakkWXeV3OrOoDYsYZL+cBI9k//P3OEoO/VnYEWPrZGM1KBciRAgMBAAE="

    func encrypt(_ password: String) throws -> String {
        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPublic,
            kSecAttrKeySizeInBits as String: 1024
        ]
        guard let data = Data(base64Encoded: Self.publicKey),
              let key = SecKeyCreateWithData(data as CFData, attributes as CFDictionary, nil),
              let encrypted = SecKeyCreateEncryptedData(key, .rsaEncryptionPKCS1, Data(password.utf8) as CFData, nil)
        else { throw SchoolError.unavailable("密码加密失败") }
        return (encrypted as Data).base64EncodedString()
    }
}
