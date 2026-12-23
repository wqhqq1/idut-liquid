import Foundation

/// 进入卡系统后拿到的通行证：之后的每个请求都要带上它。
struct CardPass: Equatable, Sendable {
    var openID: String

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
    private func enterCard() async throws -> CardPass {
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
        guard let pass = CardPass(home: page.body) else {
            throw SchoolError.unavailable("没能进入学校的玉兰卡系统，请稍后重试，或先打开网页版")
        }
        cardPass = pass
        return pass
    }

    /// 从学校的统一入口进一个应用。服务器有时直接放行，有时先给一张预填好的登录表单，要再提交一次。
    func enter(_ address: String, isInside: (HTTPResponse) -> Bool) async throws -> HTTPResponse {
        let agent = WebAgent.campus.userAgent
        let page = try await follow(address, agent: agent)
        guard !isInside(page), let key = HTMLInput.value(of: "ssokey", in: page.body) else { return page }
        guard !key.isEmpty else { throw SchoolError.needLogin("登录状态失效了，请重新登录") }
        let form = ["schoolcode", "username", "password", "ssokey"].map { ($0, HTMLInput.value(of: $0, in: page.body) ?? "") }
        return try await follow(page.url.absoluteString, post: Post(body: FormEncoding.query(form), headers: [
            "Content-Type": "application/x-www-form-urlencoded",
            "Origin": "https://api.m.dlut.edu.cn", "Referer": page.url.absoluteString
        ]), agent: agent)
    }

    /// 网页那边已经进了卡系统时，直接用它的通行证。
    func adoptCardPass(home: String) { cardPass = CardPass(home: home) ?? cardPass }

    /// 调用卡系统的接口，返回 `resultData`。
    func askCard(_ path: String, _ params: [String: String], numbers: [String: Int] = [:]) async throws -> JSON {
        let reply = try await replyFromCard(path, params, numbers: numbers)
        guard reply["success"].bool == true else {
            throw SchoolError.unavailable(reply["message"].string ?? "学校的玉兰卡系统没有返回内容，请稍后重试")
        }
        return reply["resultData"]
    }

    /// 会直接扣钱的请求用这个：只发一次，没收到明确的答复也不重发，免得扣两次。
    /// 返回空就是发出去了但不知道办没办成；学校明确说没办成时抛出错误。
    func askCardOnce(_ path: String, _ params: [String: String], numbers: [String: Int] = [:]) async throws -> JSON? {
        let pass = try await enterCard()
        guard let reply = try? await sendToCard(path, params, numbers: numbers, pass: pass) else { return nil }
        guard reply["success"].bool == true else { throw SchoolError.unavailable(reply["message"].string ?? "学校没有办成，也没说原因") }
        return reply["resultData"]
    }

    /// 返回完整的回应。
    func replyFromCard(_ path: String, _ params: [String: String], numbers: [String: Int] = [:]) async throws -> JSON {
        try await withCardPass { pass in try await sendToCard(path, params, numbers: numbers, pass: pass) }
    }

    /// 打开卡系统的一个网页，返回网页内容。参数和首页菜单里的链接一致。
    /// 大多数网页里都带着通行证，没有就说明登录过期了。付款结果页不一定带，用 `carriesPass` 关掉这项检查。
    func cardPage(_ path: String, _ params: [(String, String)], carriesPass: Bool = true) async throws -> String {
        try await withCardPass { pass in
            let query = FormEncoding.query([("openid", pass.openID)] + params)
            let page = try await follow(
                "https://card.m.dlut.edu.cn\(path)?\(query)", agent: WebAgent.campus.userAgent,
                extra: ["Referer": "https://card.m.dlut.edu.cn/homerj/openHomePage"]
            )
            if page.status >= 500 { throw SchoolError.unavailable("学校的玉兰卡系统暂时不可用（\(page.status)），请稍后重试") }
            guard page.isSuccess, page.url.host?.hasPrefix("api.m.") != true, !carriesPass || CardPass(home: page.body) != nil else {
                throw SchoolError.needLogin("玉兰卡的登录状态失效了，请重新登录")
            }
            return page.body
        }
    }

    /// 带着通行证做一件事。通行证过期时重新登录一次，过期的请求学校没有受理，所以可以重发。
    private func withCardPass<Value>(_ work: (CardPass) async throws -> Value) async throws -> Value {
        guard session != nil else { throw SchoolError.needLogin("请先登录") }
        var problem = "登录状态失效了，请重新登录"
        for _ in 0..<3 {
            var used: CardPass?
            do {
                let pass = try await enterCard()
                used = pass
                return try await work(pass)
            } catch SchoolError.needLogin(let message) {
                problem = message
                if let used {
                    if cardPass == used { cardPass = nil }
                } else if await !signInAgain() {
                    break
                }
            }
        }
        throw SchoolError.needLogin(problem)
    }

    private func sendToCard(_ path: String, _ params: [String: String], numbers: [String: Int], pass: CardPass) async throws -> JSON {
        var params: [String: Any] = params
        for (key, value) in numbers { params[key] = value }
        params["openid"] = pass.openID
        guard let text = JSON.encode(params), let sealed = envelope.seal(text), let body = JSON.encode(["datajson": sealed]) else {
            throw SchoolError.unavailable("请求没有生成，请重启应用后再试")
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
            if response.status >= 500 { throw SchoolError.unavailable("学校的玉兰卡系统暂时不可用（\(response.status)），请稍后重试") }
            throw SchoolError.needLogin("玉兰卡的登录状态失效了，请重新登录")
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
