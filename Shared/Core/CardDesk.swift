import Foundation

/// 进入卡系统后拿到的通行证：之后的每个请求都要带上它。
struct CardPass: Equatable, Sendable {
    var openID: String
    var enteredAt = Date.distantPast
    /// 学校每次给的号可能一样，靠它分清是哪一次进来的。
    private let visit = UUID()

    /// 首页里有一个隐藏的输入框放着它。
    init?(home: String) {
        guard let value = HTMLInput.value(of: "openid", in: home), !value.isEmpty else { return nil }
        openID = value
    }
}

/// 从学校网页里取标签和它的属性，不做完整的解析。
struct HTMLTag {
    var text: String

    static func all(_ element: String, in html: String) -> [HTMLTag] {
        guard let expression = try? NSRegularExpression(pattern: "<\(element)\\b[^>]*>", options: .caseInsensitive) else { return [] }
        return expression.matches(in: html, range: NSRange(html.startIndex..., in: html)).compactMap { match in
            Range(match.range, in: html).map { HTMLTag(text: String(html[$0])) }
        }
    }

    static func first(_ element: String, named name: String, in html: String) -> HTMLTag? {
        all(element, in: html).first { $0["name"] == name || $0["id"] == name }
    }

    /// 只留给人看的字：去掉程序、样式、注释和标签。
    static func plainText(_ html: String) -> String {
        ["(?is)<!--.*?-->", "(?is)<(script|style)\\b.*?</\\1>", "<[^>]+>", "\\s+"].reduce(html) {
            $0.replacingOccurrences(of: $1, with: " ", options: .regularExpression)
        }
    }

    subscript(name: String) -> String? {
        let pattern = "\\s\(name)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)')"
        guard let expression = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        for index in 1...2 {
            if let range = Range(match.range(at: index), in: text) { return Self.decode(String(text[range])) }
        }
        return nil
    }

    private static func decode(_ text: String) -> String {
        [("&quot;", "\""), ("&#34;", "\""), ("&#39;", "'"), ("&#43;", "+"), ("&#61;", "="), ("&lt;", "<"), ("&gt;", ">"), ("&amp;", "&")]
            .reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }
}

enum HTMLInput {
    /// 输入框的值，按名字或编号找。
    static func value(of name: String, in html: String) -> String? {
        HTMLTag.first("input", named: name, in: html).map { $0["value"] ?? "" }
    }
}

/// 卡系统：登录、收发请求和流水。流程和学校网页自己的程序一致。
extension SchoolClient {
    /// 学校 App 打开玉兰卡时，服务器会按登录凭据预填一张登录表单，网页马上自动提交。这里做同样的两步。
    /// 几处同时要用时只登录一次。
    func enterCard() async throws -> CardPass {
        if let cardPass { return cardPass }
        if let cardEntry { return try await cardEntry.value }
        let entry = Task { try await openCard() }
        cardEntry = entry
        defer { cardEntry = nil }
        return try await entry.value
    }

    private func openCard() async throws -> CardPass {
        await renewKeyIfNeeded()
        let page = try await enter(SchoolLinks.cardHome) { CardPass(home: $0.body) != nil }
        guard var pass = CardPass(home: page.body) else {
            throw SchoolError.unavailable("暂时无法进入玉兰卡系统，请稍后重试或使用网页版")
        }
        pass.enteredAt = now()
        cardPass = pass
        return pass
    }

    /// 从学校的统一入口进一个应用。服务器有时直接放行，有时先给一张预填好的登录表单，要再提交一次。
    func enter(_ address: String, isInside: (HTTPResponse) -> Bool) async throws -> HTTPResponse {
        let agent = WebAgent.campus.userAgent
        let page = try await follow(address, agent: agent)
        guard !isInside(page), let key = HTMLInput.value(of: "ssokey", in: page.body) else { return page }
        guard !key.isEmpty else { throw SchoolError.needLogin("登录已过期，请重新登录") }
        let form = ["schoolcode", "username", "password", "ssokey"].map { ($0, HTMLInput.value(of: $0, in: page.body) ?? "") }
        return try await follow(page.url.absoluteString, post: Post(body: FormEncoding.query(form), headers: [
            "Content-Type": "application/x-www-form-urlencoded",
            "Origin": "https://api.m.dlut.edu.cn", "Referer": page.url.absoluteString
        ]), agent: agent)
    }

    /// 网页那边已经进了卡系统时，直接用它的通行证。
    func adoptCardPass(home: String) {
        guard var pass = CardPass(home: home) else { return }
        pass.enteredAt = now()
        cardPass = pass
    }

    /// 调用卡系统的接口，返回 `resultData`。
    func askCard(_ path: String, _ params: [String: String], numbers: [String: Int] = [:]) async throws -> JSON {
        try await askCard(path, params, numbers: numbers, missing: "") { $0 }
    }

    /// 同上，再从里面取要的内容。取不出来也算出错，会先续上登录再问一次，还不行才说 `missing`。
    func askCard<Value>(
        _ path: String, _ params: [String: String], numbers: [String: Int] = [:], missing: String, _ read: (JSON) -> Value?
    ) async throws -> Value {
        try await withCardPass { pass in
            let reply = try await sendToCard(path, params, numbers: numbers, pass: pass)
            guard reply["success"].bool == true else {
                throw reply["message"].string.map(SchoolError.refused) ?? .unavailable("玉兰卡系统没有响应，请稍后重试")
            }
            guard let value = read(reply["resultData"]) else { throw SchoolError.unavailable(missing) }
            return value
        }
    }

    /// 会直接扣钱的请求用这个：发出去以后无论出什么错都不自动重发，免得扣两次。所以发之前先把旧的登录换掉。
    /// 返回空就是发出去了但不知道办没办成；学校明确说没办成时抛出错误。
    func askCardOnce(_ path: String, _ params: [String: String], numbers: [String: Int] = [:]) async throws -> JSON? {
        if let cardPass, isOld(cardPass) { forgetVisits() }
        let pass = try await withCardPass { $0 }
        guard let reply = try? await post(path, params, numbers: numbers, pass: pass) else { return nil }
        do { try Self.checkLogin(reply) } catch {
            forgetVisits()
            throw SchoolError.refused("登录已过期，本次未提交，请再试一次")
        }
        guard reply["success"].bool == true else { throw SchoolError.refused(reply["message"].string ?? "操作失败，学校未说明原因") }
        return reply["resultData"]
    }

    /// 返回完整的回应。
    func replyFromCard(_ path: String, _ params: [String: String], numbers: [String: Int] = [:]) async throws -> JSON {
        try await withCardPass { pass in try await sendToCard(path, params, numbers: numbers, pass: pass) }
    }

    /// 打开卡系统的一个网页，从里面取要的内容，取不出来就说 `missing`。参数和首页菜单里的链接一致。
    /// 大多数网页里都带着通行证，没有就说明登录过期了。付款结果页不一定带，用 `carriesPass` 关掉这项检查。
    func cardPage<Value>(
        _ path: String, _ params: [(String, String)], carriesPass: Bool = true, missing: String, _ read: (String) -> Value?
    ) async throws -> Value {
        try await withCardPass { pass in
            let query = FormEncoding.query([("openid", pass.openID)] + params)
            let page = try await follow(
                "https://card.m.dlut.edu.cn\(path)?\(query)", agent: WebAgent.campus.userAgent,
                extra: ["Referer": "https://card.m.dlut.edu.cn/homerj/openHomePage"]
            )
            if page.status >= 500 { throw SchoolError.unavailable("玉兰卡系统暂时不可用（\(page.status)），请稍后重试") }
            let value = read(page.body)
            // 没到开放时间时换了一张网页，上面写着原因，不一定带通行证。
            if value == nil, let notice = ClosedNotice(page.body) { throw SchoolError.closed(notice) }
            guard page.isSuccess, page.url.host?.hasPrefix("api.m.") != true, !carriesPass || CardPass(home: page.body) != nil else {
                throw Self.cardExpired
            }
            guard let value else {
                throw SchoolError.soundsLikeLogin(HTMLTag.plainText(page.body)) ? Self.cardExpired : .unavailable(missing)
            }
            return value
        }
    }

    private static let cardExpired = SchoolError.needLogin("玉兰卡登录已过期，请重新登录")

    /// 带着通行证做一件事。出错时先重新进一次卡系统，和把应用划掉重开一样；还不行就重新登录学校，再不行才报错。
    private func withCardPass<Value>(_ work: (CardPass) async throws -> Value) async throws -> Value {
        var used: CardPass?
        return try await retrying(.card) { error in
            // 进都没进去，再进一次也一样。
            guard let used else { return false }
            // 别处已经换过通行证了，用新的再试。
            guard cardPass == used else { return true }
            // 没说是登录的问题，又刚进来不久，多半是学校自己的事。
            if case .needLogin = error {} else if !isOld(used) { return false }
            forgetVisits()
            return true
        } _: {
            used = nil
            let pass = try await enterCard()
            used = pass
            return try await work(pass)
        }
    }

    private func isOld(_ pass: CardPass) -> Bool { now().timeIntervalSince(pass.enteredAt) >= 600 }

    private func sendToCard(_ path: String, _ params: [String: String], numbers: [String: Int], pass: CardPass) async throws -> JSON {
        let reply = try await post(path, params, numbers: numbers, pass: pass)
        try Self.checkLogin(reply)
        return reply
    }

    /// 有时登录过期了，学校照样正常回话，只在说明里写一句“openid无效”。
    private static func checkLogin(_ reply: JSON) throws {
        guard reply["success"].bool != true, let message = reply["message"].string, SchoolError.soundsLikeLogin(message) else { return }
        throw SchoolError.needLogin("玉兰卡登录已过期，请重新登录（\(message)）")
    }

    private func post(_ path: String, _ params: [String: String], numbers: [String: Int], pass: CardPass) async throws -> JSON {
        var params: [String: Any] = params
        for (key, value) in numbers { params[key] = value }
        params["openid"] = pass.openID
        guard let text = JSON.encode(params), let sealed = envelope.seal(text), let body = JSON.encode(["datajson": sealed]) else {
            throw SchoolError.unavailable("请求生成失败，请重启应用后重试")
        }
        let base = "https://card.m.dlut.edu.cn"
        let response = try await follow(
            "\(base)\(path)?openid=\(FormEncoding.encode(pass.openID))&connect_redirect=1",
            post: Post(body: body, headers: [
                "Content-Type": "application/json", "X-Requested-With": "XMLHttpRequest", "Origin": base,
                "Referer": "\(base)/homerj/openHomePage"
            ]),
            agent: WebAgent.campus.userAgent
        )
        // 登录过期时会回到登录页，或者直接拒绝。
        guard response.isSuccess, let root = JSON(text: envelope.openBody(response.body) ?? response.body), root.object != nil else {
            if response.status >= 500 { throw SchoolError.unavailable("玉兰卡系统暂时不可用（\(response.status)），请稍后重试") }
            throw Self.cardExpired
        }
        return root
    }

    /// 一段日期内的流水，新的在前。学校一次最多给 31 天。
    func cardTrades(from start: Date, to end: Date) async throws -> [CardTrade] {
        let result = try await askCard("/selftrade/queryCardSelfTradeList", [
            "beginDate": CardTrade.dayText(start), "endDate": CardTrade.dayText(end), "tradeType": "-1"
        ])
        return CardTrade.parse(result)
    }
}
