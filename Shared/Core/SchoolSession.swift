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
    /// 用密码登录的时间，续期不会改它。旧版本存下来的会话里没有。
    var signedInAt: Date?

    /// 过了有效期的一半就续，和官方客户端一致。
    ///
    /// 撑不到 `next`（下次有机会续的时间）的也要提前续。小组件夜里不更新，不这样做过一夜就失效了。
    func skeyRefreshDue(at now: Date, before next: Date? = nil) -> Bool {
        Self.isDue(savedAt: skeySavedAt, lifetime: Double(max(skeyHours, 1)) * 3600, now: now, next: next)
    }

    private static func isDue(savedAt: Date, lifetime: TimeInterval, now: Date, next: Date?) -> Bool {
        if now.timeIntervalSince(savedAt) >= lifetime / 2 { return true }
        return next.map { savedAt + lifetime < $0 + 1200 } ?? false
    }

    var ticketLifetime: TimeInterval {
        guard let first = ticketItems.first, let seconds = first["expires"].double, seconds > 0 else { return 28_800 }
        return seconds
    }

    func ticketRefreshDue(at now: Date, before next: Date? = nil) -> Bool {
        guard let savedAt = ticketsSavedAt, !ticketItems.isEmpty else { return true }
        return Self.isDue(savedAt: savedAt, lifetime: ticketLifetime, now: now, next: next)
    }

    /// 登录状态换没换过，看这几个时间就知道。
    struct Stamp: Equatable, Sendable {
        var signedInAt: Date?
        var skeySavedAt: Date
        var ticketsSavedAt: Date?
    }

    var stamp: Stamp { Stamp(signedInAt: signedInAt, skeySavedAt: skeySavedAt, ticketsSavedAt: ticketsSavedAt) }

    /// 应用和小组件会各自续期，一边续了 skey，另一边续了票据。合起来取各自新的那份，免得互相盖掉。
    func merging(_ other: SchoolSession) -> SchoolSession {
        guard other.studentNumber == studentNumber else { return self }
        // 重新登录过的整份都是新的，不和以前的混着用。
        let (mine, theirs) = (signedInAt ?? .distantPast, other.signedInAt ?? .distantPast)
        guard mine == theirs else { return mine > theirs ? self : other }
        var merged = self
        if other.skeySavedAt > skeySavedAt {
            (merged.skey, merged.skeySavedAt, merged.skeyHours) = (other.skey, other.skeySavedAt, other.skeyHours)
        }
        if (other.ticketsSavedAt ?? .distantPast) > (ticketsSavedAt ?? .distantPast) {
            (merged.tickets, merged.ticketsSavedAt, merged.renewToken) = (other.tickets, other.ticketsSavedAt, other.renewToken)
        }
        return merged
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
    /// 学校用它认设备，小组件登录时要和应用用同一个。
    var clientID: String?
    /// 学校连着几次没让自动登录通过，例如要验证码。
    var refusals: Int?
    var pausedUntil: Date?

    func canTry(at now: Date) -> Bool { now >= pausedUntil ?? .distantPast }

    /// 小组件一天要更新几十次，不停下来会把账号试到锁住。第一次停一小时，之后翻倍，最多半天。
    mutating func pause(at now: Date) {
        let count = (refusals ?? 0) + 1
        refusals = count
        pausedUntil = now + 3600 * min(12, pow(2, Double(min(count, 5) - 1)))
    }

    mutating func resume() { (refusals, pausedUntil) = (nil, nil) }
}
