import Foundation

/// 网页那边的登录状态是什么时候铺的，还能不能接着用。
///
/// 学校各个网站的登录状态只留在内存里，应用开多久就留多久。过期以后，有的网站不会自己重新登录，只会一直报错，
/// 旧的还会盖住新续好的。所以登录换过或者放久了，就当作刚打开应用，从头登录一遍。
struct WebVisit: Sendable {
    static let idleLimit: TimeInterval = 20 * 60

    private var login: SchoolSession.Stamp?
    private var usedAt = Date.distantPast

    /// 还没用过的本来就是干净的，不用重来。
    func isStale(for login: SchoolSession.Stamp?, at now: Date) -> Bool {
        guard let old = self.login else { return false }
        return old != login || now.timeIntervalSince(usedAt) > Self.idleLimit
    }

    mutating func use(_ login: SchoolSession.Stamp?, at now: Date) {
        self.login = login
        usedAt = now
    }

    /// 网页关掉的时候，从这时起才算放着没用。
    mutating func leave(at now: Date) { if login != nil { usedAt = now } }
}

/// 认出学校的登录页。登录状态有效时这些地址会马上跳走，停在上面就说明过期了。
/// 地址参考 my-dut（GPL-3.0）的 ui/IosSportsWebScreen.kt 和 data/ScheduleRepository.kt。
enum LoginPage {
    static func matches(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased(), host.hasSuffix(".dlut.edu.cn") else { return false }
        let path = url.path.lowercased()
        switch host {
        case "api.m.dlut.edu.cn": return path.hasPrefix("/login") || path.hasPrefix("/oauth/authorize")
        case "jxgl.dlut.edu.cn": return path.hasSuffix("/student/login")
        case "webvpn.dlut.edu.cn": return path == "/login" || path.hasSuffix("/cas/login")
        default: return path.hasSuffix("/cas/login")
        }
    }

    /// 登录好以后要去的地址。统一认证的登录页带着原来要去的网站，重新打开它就会跳回去；
    /// 教务自己的登录页不认统一认证，要先走它的统一认证入口。
    static func way(from url: URL?, to address: String) -> [String] {
        guard let url else { return [address] }
        if url.host?.lowercased() == "jxgl.dlut.edu.cn" { return [SchoolLinks.academicLogin, address] }
        if let stops = stops(atGateway: url, to: address) { return stops }
        let hasService = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.contains { $0.name == "service" } == true
        return url.path.lowercased().hasSuffix("/cas/login") && hasService ? [url.absoluteString] : [address]
    }

    /// WebVPN 登录好以后只会回到它自己的首页，不记得原来要去哪。停在它的首页或登录页时，给出接着该打开的地址。
    /// 本来就是要看 WebVPN 自己的页面时为空。
    static func stops(atGateway url: URL, to address: String) -> [String]? {
        guard isGatewayPage(url), URL(string: address).map(isGatewayPage) != true else { return nil }
        return url.path.lowercased().hasPrefix("/login") ? [SportsPlatform.gatewayLogin, address] : [address]
    }

    /// WebVPN 自己的页面。经它打开的校内网站，路径里都有一长串加密过的主机名。
    static func isGatewayPage(_ url: URL) -> Bool {
        url.host?.lowercased() == "webvpn.dlut.edu.cn"
            && url.path.range(of: #"^/[a-z]+(-\d+)?/[0-9a-f]{32,}"#, options: .regularExpression) == nil
    }
}
