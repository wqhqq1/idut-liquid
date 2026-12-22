import Foundation

/// 登录后学校下发的全部凭据。整份只存进钥匙串，不写日志，也不进普通文件。
struct SchoolSession: Codable, Equatable, Sendable {
    var skey: String
    var skeySavedAt: Date
    var skeyHours: Int
    /// 玉兰卡、服务列表等接口的令牌。
    var verify: String?
    /// 各业务域的统一认证票据，续票时要把原始内容交回去。
    var tickets: String?
    var ticketsSavedAt: Date?
    /// 学校给的续票令牌，不是用户的密码。
    var renewToken: String?
    var name: String?
    var studentNumber: String
    var identity: String?
    var userID: String?

    var skeyRefreshDue: Bool { skeyRefreshDue(at: Date()) }

    /// 过了有效期的一半就续，和官方客户端一致。
    func skeyRefreshDue(at now: Date) -> Bool {
        now.timeIntervalSince(skeySavedAt) >= Double(max(skeyHours, 1)) * 3600 / 2
    }

    var ticketLifetime: TimeInterval {
        guard let first = ticketItems.first, let seconds = first["expires"].double, seconds > 0 else { return 28_800 }
        return seconds
    }

    func ticketRefreshDue(at now: Date) -> Bool {
        guard let savedAt = ticketsSavedAt, !ticketItems.isEmpty else { return true }
        return now.timeIntervalSince(savedAt) > ticketLifetime / 2
    }

    var ticketItems: [JSON] {
        guard let tickets, let list = JSON(text: tickets)?.array else { return [] }
        return list.filter { $0["name"].string != nil && $0["value"].string != nil }
    }

    /// 由会话重建 Cookie。票据只在有效期的前一半里使用，过期的不再写入。
    func cookies(now: Date = Date()) -> [StoredCookie] {
        var result = [
            StoredCookie(
                name: "whistlekey", value: skey, domain: "dlut.edu.cn", hostOnly: false,
                expires: now.addingTimeInterval(StoredCookie.sessionLifetime)
            )
        ]
        for item in ticketItems {
            guard let name = item["name"].string, let value = item["value"].string else { continue }
            let domain = item["domain"].string ?? ".dlut.edu.cn"
            let dotted = domain.hasPrefix(".")
            let lifetime = item["expires"].double ?? 14_400
            let expires = (ticketsSavedAt ?? now).addingTimeInterval(lifetime / 2)
            guard expires > now else { continue }
            result.append(StoredCookie(
                name: name, value: value,
                domain: dotted ? String(domain.dropFirst()) : domain,
                hostOnly: !dotted, expires: expires
            ))
        }
        return result
    }
}

/// 学号密码登录需要的设备信息。
struct DeviceProfile: Sendable {
    var clientID: String
    var systemVersion: String
    var model: String
}

protocol PasswordEncryptor: Sendable {
    /// RSA PKCS#1 v1.5 加密后的 Base64。
    func encrypt(_ password: String) throws -> String
}

/// 会话和（用户允许时）学号密码的安全存放处。
protocol CredentialStore: Sendable {
    func loadSession() -> SchoolSession?
    func saveSession(_ session: SchoolSession?)
    func loadCredentials() -> Credentials?
    func saveCredentials(_ credentials: Credentials?)
}

struct Credentials: Codable, Equatable, Sendable {
    var studentNumber: String
    var password: String
}
