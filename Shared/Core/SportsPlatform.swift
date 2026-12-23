import CryptoKit
import Foundation

/// 学校的体育平台。服务器在校内，校外经学校的 WebVPN 访问，在校园网里直接连。
/// 地址、签名和登录步骤移植自 my-dut（GPL-3.0）的 data/SportsPlatform.kt 和 data/SportsRepository.kt。
enum SportsPlatform {
    static let gateway = "https://webvpn.dlut.edu.cn"
    static let gatewayLogin = gateway + "/login?cas_login=true"
    /// 体育平台在 WebVPN 里的地址，由主机名加密得到，是固定的。
    static let tunnel = gateway + "/http-8081/57787a7876706e323032336b657940242a485056ad52cb00fc19b469c2e3"
    /// 校内地址，在校园网里才连得上。
    static let campus = "http://202.118.65.138:8081"
    static let runPage = tunnel + "/mobilenew/#/extExercise"
    private static let direct = #"^https?://202\.118\.65\.138(:8081)?(?=/|$)"#

    /// 校内地址换成 WebVPN 的地址，其余不动。
    static func tunneled(_ address: String) -> String {
        address.replacingOccurrences(of: direct, with: tunnel, options: [.regularExpression, .caseInsensitive])
    }

    /// WebVPN 的地址换回校内地址，其余不动。
    static func direct(_ address: String) -> String { address.replacingOccurrences(of: tunnel, with: campus, options: .caseInsensitive) }

    static func isDirect(_ url: URL) -> Bool { url.host == "202.118.65.138" }
    static func isTunneled(_ url: URL) -> Bool { url.absoluteString.hasPrefix(tunnel) }

    /// 在校园网里，WebVPN 不替人转发，登录好以后会把人转回校内的原地址。
    /// 这时再换成 WebVPN 的地址，两边就会来回转个没完，要改成直接连。
    static func leadsToCampus(_ reply: HTTPResponse) -> Bool {
        reply.url.absoluteString.hasPrefix(gateway) && (300..<400).contains(reply.status) && reply.destination.map(isDirect) == true
    }

    /// 已经到了平台自己的网页。
    static func isInside(_ url: URL) -> Bool {
        (url.absoluteString.hasPrefix(gateway) || isDirect(url)) && (url.path.contains("/mobilenew") || url.path.contains("/mobile/"))
    }

    /// 学校服务列表里通往体育平台的那一项。名字越靠前越像。
    static func entry(in services: [SchoolService]) -> SchoolService? {
        for name in ["体质", "体育", "健身", "校园跑", "长跑", "运动"] {
            if let hit = services.first(where: { $0.canOpen && $0.name.contains(name) }) { return hit }
        }
        return nil
    }

    /// 参数按名字排好拼起来，加上固定的尾巴再取摘要。次数接口会核对，用的是 SHA-1。
    static func sign(_ params: [String: String]) -> String {
        let text = params.filter { $0.key != "sign" && !$0.value.isEmpty }.sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value)&" }.joined() + "key=8d6c5b73a50d4707bd71c93882ddbc8b"
        return Insecure.SHA1.hash(data: Data(text.utf8)).map { String(format: "%02X", $0) }.joined()
    }

    static func body(userID: String) -> String {
        JSON.encode(["userId": userID, "sign": sign(["userId": userID])]) ?? "{}"
    }

    /// 每学期的成绩汇总，最近的学期在最前面。
    static let results = "crmTesult/selectResultList"
    /// 健身长跑页面自己会读的那个接口，里面有本学期的完成进度。
    static let rule = "extExercise/findExeRule"

    /// 从学期汇总里算出次数：长跑全算，社团和竞赛各自最多抵 10 次。
    static func count(results text: String, required: Int?, now: Date) -> SportsCount? {
        guard let root = JSON(text: text), root["status"].string == "PASS" else { return nil }
        let term = root["dataList"].array?.first ?? root["data"]
        guard let runs = term["enduranceNum"].int else { return nil }
        let clubs = term["communityNum"].int ?? 0, contests = term["oncampusNum"].int ?? 0
        let credit = [clubs, contests].reduce(0) { $0 + min(max($1, 0), SportsCount.largestCredit) }
        return SportsCount(
            done: runs + credit, required: required ?? SportsCount.usualRequired, runs: runs, clubs: clubs, contests: contests, readAt: now
        )
    }

    /// 学期汇总读不到时，用长跑页面的完成进度。
    static func count(rule text: String, now: Date) -> SportsCount? {
        guard let root = JSON(text: text), root["status"].string == "PASS", let progress = find("completion_progress", in: root.raw) else { return nil }
        func sum(_ whole: String, _ parts: String...) -> Int? {
            if let value = progress[whole].int { return value }
            let values = parts.compactMap { progress[$0].int }
            return values.isEmpty ? nil : values.reduce(0, +)
        }
        guard let done = sum("term_completion", "term_am_completion", "term_pm_completion") else { return nil }
        let required = sum("term_require", "term_am_require", "term_pm_require").flatMap { $0 > 0 ? $0 : nil }
        return SportsCount(done: done, required: required ?? SportsCount.usualRequired, readAt: now)
    }

    private static func find(_ key: String, in value: Any?, depth: Int = 0) -> JSON? {
        guard depth < 5 else { return nil }
        if let object = value as? [String: Any] {
            if object[key] is [String: Any] { return JSON(object[key]) }
            return object.values.lazy.compactMap { find(key, in: $0, depth: depth + 1) }.first
        }
        return (value as? [Any])?.lazy.compactMap { find(key, in: $0, depth: depth + 1) }.first
    }
}

/// 怎么连体育平台。存下来的地址都写成 WebVPN 的，用的时候再换。
enum SportsRoute: Sendable {
    case tunnel, campus

    func address(_ address: String) -> String { self == .campus ? SportsPlatform.direct(address) : SportsPlatform.tunneled(address) }

    /// 平台自己的网页发请求时带的来源。
    var origin: String { self == .campus ? SportsPlatform.campus : SportsPlatform.gateway }
    var referer: String { address(SportsPlatform.tunnel) + "/mobilenew/" }
}

/// 体育平台的登录凭据，从平台自己的网页请求里拿到，存在钥匙串里给小组件接着用。
struct SportsPass: Codable, Equatable, Sendable {
    /// 接口的前缀，以 / 结尾。
    var base: String
    /// 平台网页发请求时带的凭据。
    var headers: [String: String]
    var userID: String
    var cookie: String
    /// 直接连校内地址时带的。
    var campusCookie: String?
    /// 学校服务列表里通往平台的那一项，重新登录时从这里进。
    var entry: SchoolService?
    /// 令牌的来处，用网页登录时记下的。
    var recipe: SportsRecipe?
    /// 找过令牌的来处了，不管找没找到。
    var isExamined: Bool?
    /// 连着几次没能自己重新登录，和下次什么时候再试。
    var failures: Int?
    var pausedUntil: Date?

    func canRenew(at now: Date) -> Bool { now >= pausedUntil ?? .distantPast }

    /// 小组件一天要更新几十次，登不上就先歇着。第一次停半小时，之后翻倍，最多半天。
    func paused(at now: Date) -> SportsPass {
        var pass = self
        let count = (failures ?? 0) + 1
        pass.failures = count
        pass.pausedUntil = now + 1800 * min(24, pow(2, Double(min(count, 6) - 1)))
        return pass
    }

    var renewed: SportsPass {
        var pass = self
        (pass.failures, pass.pausedUntil) = (nil, nil)
        return pass
    }
}

/// 不经过网页，直接向体育平台读次数。
struct SportsReader: Sendable {
    var transport: any HTTPTransport

    func count(with pass: SportsPass, required: Int?, now: Date, route: SportsRoute = .tunnel) async throws -> SportsCount {
        let results = try await ask(SportsPlatform.results, pass, route)
        if let count = SportsPlatform.count(results: results.body, required: required, now: now) { return count }
        if let count = SportsPlatform.count(rule: try await ask(SportsPlatform.rule, pass, route).body, now: now) { return count }
        // 被转去登录页是 WebVPN 不认了，平台自己回话但不给数据是平台的登录过期了。
        if results.isSuccess { throw SchoolError.needLogin("体育平台的登录过期了") }
        let destination = results.destination.map { "，转去 " + SportsAttempt.place($0) } ?? ""
        throw SchoolError.needLogin("WebVPN 的登录过期了（\(results.status)\(destination)）")
    }

    /// 先走 WebVPN。它把人转回校内地址，就说明在校园网里，改成直接问。
    private func ask(_ path: String, _ pass: SportsPass, _ route: SportsRoute) async throws -> HTTPResponse {
        let reply = try await send(path, pass, route)
        return SportsPlatform.leadsToCampus(reply) ? try await send(path, pass, .campus) : reply
    }

    private func send(_ path: String, _ pass: SportsPass, _ route: SportsRoute) async throws -> HTTPResponse {
        guard let url = URL(string: route.address(pass.base) + path) else { throw SchoolError.unavailable("地址无效") }
        var headers = pass.headers
        headers["Content-Type"] = "application/json;charset=UTF-8"
        headers["Accept"] = "application/json, text/plain, */*"
        headers["X-Requested-With"] = "XMLHttpRequest"
        headers["User-Agent"] = WebAgent.campus.userAgent
        headers["Origin"] = route.origin
        headers["Referer"] = route.referer
        // WebVPN 的登录状态不发给校内地址，那边没有加密。
        headers["Cookie"] = route == .campus ? pass.campusCookie : pass.cookie
        return try await transport.send(HTTPRequest(url: url, method: "POST", headers: headers, body: SportsPlatform.body(userID: pass.userID)))
    }
}
