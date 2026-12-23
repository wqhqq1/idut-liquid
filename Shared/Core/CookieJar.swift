import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct StoredCookie: Hashable, Sendable {
    var name: String
    var value: String
    /// 不带开头的点。
    var domain: String
    /// true 表示只发给这个主机本身，不发给子域名。
    var hostOnly: Bool
    var path: String
    var expires: Date

    static let sessionLifetime: TimeInterval = 14 * 24 * 3600

    init(name: String, value: String, domain: String, hostOnly: Bool, path: String = "/", expires: Date) {
        self.name = name
        self.value = value
        self.domain = domain
        self.hostOnly = hostOnly
        self.path = path.isEmpty ? "/" : path
        self.expires = expires
    }

    init(_ cookie: HTTPCookie) {
        let dotted = cookie.domain.hasPrefix(".")
        self.init(
            name: cookie.name,
            value: cookie.value,
            domain: dotted ? String(cookie.domain.dropFirst()) : cookie.domain,
            hostOnly: !dotted,
            path: cookie.path,
            expires: cookie.expiresDate ?? Date().addingTimeInterval(Self.sessionLifetime)
        )
    }

    var httpCookie: HTTPCookie? {
        HTTPCookie(properties: [
            .name: name,
            .value: value,
            .domain: hostOnly ? domain : "." + domain,
            .path: path,
            .expires: expires
        ])
    }

    func matches(host: String, path requestPath: String, now: Date) -> Bool {
        guard expires > now else { return false }
        guard host == domain || (!hostOnly && host.hasSuffix("." + domain)) else { return false }
        if path == "/" || requestPath == path { return true }
        return requestPath.hasPrefix(path.hasSuffix("/") ? path : path + "/")
    }
}

/// 只在内存里的 Cookie 存储。原生请求和网页共用这一份，重启后由钥匙串里的会话重建。
struct CookieJar: Sendable {
    private(set) var cookies: [StoredCookie] = []

    mutating func store(_ cookie: StoredCookie, now: Date = Date()) {
        cookies.removeAll { $0.name == cookie.name && $0.domain == cookie.domain && $0.path == cookie.path }
        if cookie.expires > now && !cookie.value.isEmpty { cookies.append(cookie) }
    }

    /// 清掉某个名字的所有旧副本，避免新旧两张票一起发出去。
    mutating func removeAll(named name: String) {
        cookies.removeAll { $0.name == name }
    }

    mutating func removeAll() { cookies.removeAll() }

    mutating func keep(_ isKept: (StoredCookie) -> Bool) { cookies.removeAll { !isKept($0) } }

    /// 同名 Cookie 只发路径最具体的那一份。
    func header(for url: URL, now: Date = Date()) -> String? {
        guard let host = url.host?.lowercased() else { return nil }
        let path = url.path.isEmpty ? "/" : url.path
        var best: [String: StoredCookie] = [:]
        var order: [String] = []
        for cookie in cookies where cookie.matches(host: host, path: path, now: now) {
            if let previous = best[cookie.name] {
                if cookie.path.count >= previous.path.count { best[cookie.name] = cookie }
            } else {
                best[cookie.name] = cookie
                order.append(cookie.name)
            }
        }
        guard !order.isEmpty else { return nil }
        return order.compactMap { best[$0] }.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
    }

    func contains(named names: Set<String>, now: Date = Date()) -> Bool {
        cookies.contains { names.contains($0.name) && $0.expires > now }
    }
}
