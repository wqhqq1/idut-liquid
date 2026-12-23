import Foundation
import Security

/// 登录凭据只存在本机钥匙串：不进 iCloud，不进备份，也不写进普通文件。
///
/// 登录会话和密码放在应用和小组件共用的分组里，小组件才能自己更新，登录过期时也能自己重新登录。
/// 钥匙串写不进去时（个别预览环境会这样）只留在内存里，关掉应用就没了。
final class KeychainStore: CredentialStore, @unchecked Sendable {
    enum Owner { case app, widget }

    private let owner: Owner
    private let service = "idut.liquid.credentials"
    private let lock = NSLock()
    private var fallback: [String: Data] = [:]

    init(_ owner: Owner) { self.owner = owner }

    // MARK: 会话

    func loadSession() -> SchoolSession? {
        if let group = SharedStore.group, let data = read("session", group: group) { return decode(data) }
        guard owner == .app, let data = read("session", group: nil) ?? lock.withLock({ fallback["session"] }) else { return nil }
        let session: SchoolSession? = decode(data)
        // 旧版本存在应用自己的分组里，读到就搬过去。
        if session != nil, SharedStore.group != nil { saveSession(session) }
        return session
    }

    func saveSession(_ session: SchoolSession?) {
        let data = session.flatMap { try? JSONEncoder().encode($0) }
        if owner == .widget {
            // 只更新，不新建：用户可能刚在应用里退出了登录。
            if let data, let group = SharedStore.group { _ = update("session", data, group: group) }
            return
        }
        guard let data else { return remove("session") }
        if let group = SharedStore.group {
            if update("session", data, group: group) { return }
            remove("session")
            if add("session", data, group: group) { return }
        }
        remove("session")
        if !add("session", data, group: nil) { lock.withLock { fallback["session"] = data } }
    }

    // MARK: 体育平台

    /// 和会话放在同一个分组里，小组件才能自己更新打卡次数。
    func loadSports() -> SportsPass? { SharedStore.group.flatMap { read("sports", group: $0) }.flatMap(decode) }

    /// 小组件只能更新已经存着的：用户可能刚在应用里退出了登录。
    func saveSports(_ pass: SportsPass?) {
        guard let group = SharedStore.group else { return }
        guard let pass, let data = try? JSONEncoder().encode(pass) else { return owner == .app ? remove("sports") : () }
        if !update("sports", data, group: group), owner == .app { _ = add("sports", data, group: group) }
    }

    // MARK: 密码

    func loadCredentials() -> Credentials? {
        if let group = SharedStore.group, let data = read("credentials", group: group) { return decode(data) }
        guard owner == .app, let data = read("credentials", group: nil) ?? lock.withLock({ fallback["credentials"] }) else { return nil }
        let credentials: Credentials? = decode(data)
        // 旧版本只存在应用自己的分组里，读到就搬过去，小组件才能用。
        if credentials != nil, SharedStore.group != nil { saveCredentials(credentials) }
        return credentials
    }

    /// 小组件只能改已经存着的，或者在密码不对时删掉它。
    func saveCredentials(_ credentials: Credentials?) {
        guard let credentials, let data = try? JSONEncoder().encode(credentials) else { return remove("credentials") }
        if let group = SharedStore.group, update("credentials", data, group: group) || owner == .widget { return }
        guard owner == .app else { return }
        remove("credentials")
        if let group = SharedStore.group, add("credentials", data, group: group) { return }
        if !add("credentials", data, group: nil) { lock.withLock { fallback["credentials"] = data } }
    }

    // MARK: 钥匙串

    /// 不指定分组时，查询和删除会覆盖应用能用的全部分组。
    private func query(_ account: String, group: String?) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        if let group { query[kSecAttrAccessGroup as String] = group }
        return query
    }

    private func read(_ account: String, group: String?) -> Data? {
        var request = query(account, group: group)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        return SecItemCopyMatching(request as CFDictionary, &item) == errSecSuccess ? item as? Data : nil
    }

    private func update(_ account: String, _ data: Data, group: String) -> Bool {
        SecItemUpdate(query(account, group: group) as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecSuccess
    }

    private func add(_ account: String, _ data: Data, group: String?) -> Bool {
        var request = query(account, group: group)
        request[kSecValueData as String] = data
        request[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(request as CFDictionary, nil) == errSecSuccess
    }

    private func remove(_ account: String) {
        SecItemDelete(query(account, group: nil) as CFDictionary)
        lock.withLock { fallback[account] = nil }
    }

    private func decode<Value: Decodable>(_ data: Data) -> Value? { try? JSONDecoder().decode(Value.self, from: data) }
}
