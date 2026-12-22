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

/// 从学校网页里取输入框的值。
enum HTMLInput {
    static func value(of name: String, in html: String) -> String? {
        guard let tags = try? NSRegularExpression(pattern: "<input\\b[^>]*>", options: .caseInsensitive) else { return nil }
        for match in tags.matches(in: html, range: NSRange(html.startIndex..., in: html)) {
            guard let range = Range(match.range, in: html) else { continue }
            let tag = String(html[range])
            guard attribute("name", in: tag) == name || attribute("id", in: tag) == name else { continue }
            return attribute("value", in: tag) ?? ""
        }
        return nil
    }

    private static func attribute(_ name: String, in tag: String) -> String? {
        let pattern = "\\s\(name)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)')"
        guard let expression = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = expression.firstMatch(in: tag, range: NSRange(tag.startIndex..., in: tag)) else { return nil }
        for index in 1...2 {
            if let range = Range(match.range(at: index), in: tag) { return decode(String(tag[range])) }
        }
        return nil
    }

    private static func decode(_ text: String) -> String {
        [("&quot;", "\""), ("&#34;", "\""), ("&#39;", "'"), ("&#43;", "+"), ("&#61;", "="), ("&lt;", "<"), ("&gt;", ">"), ("&amp;", "&")]
            .reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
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
        let agent = WebAgent.campus.userAgent
        var page = try await follow(SchoolLinks.cardHome, agent: agent)
        if CardPass(home: page.body) == nil, let key = HTMLInput.value(of: "ssokey", in: page.body) {
            guard !key.isEmpty else { throw SchoolError.needLogin("登录状态失效了，请重新登录") }
            let form = ["schoolcode", "username", "password", "ssokey"].map { ($0, HTMLInput.value(of: $0, in: page.body) ?? "") }
            page = try await follow(page.url.absoluteString, post: Post(body: FormEncoding.query(form), headers: [
                "Content-Type": "application/x-www-form-urlencoded",
                "Origin": "https://api.m.dlut.edu.cn", "Referer": page.url.absoluteString
            ]), agent: agent)
        }
        guard let pass = CardPass(home: page.body) else {
            throw SchoolError.unavailable("没能进入学校的玉兰卡系统，请稍后重试，或先打开网页版")
        }
        cardPass = pass
        return pass
    }

    /// 网页那边已经进了卡系统时，直接用它的通行证。
    func adoptCardPass(home: String) { cardPass = CardPass(home: home) ?? cardPass }

    /// 调用卡系统的读取接口，返回 `resultData`。
    func askCard(_ path: String, _ params: [String: String]) async throws -> JSON {
        let reply = try await replyFromCard(path, params)
        guard reply["success"].bool == true else {
            throw SchoolError.unavailable(reply["message"].string ?? "学校的玉兰卡系统没有返回内容，请稍后重试")
        }
        return reply["resultData"]
    }

    /// 返回完整的回应。通行证过期时重新登录一次，过期的请求学校没有受理，所以可以重发。
    func replyFromCard(_ path: String, _ params: [String: String]) async throws -> JSON {
        guard session != nil else { throw SchoolError.needLogin("请先登录") }
        var problem = "登录状态失效了，请重新登录"
        for _ in 0..<3 {
            var used: CardPass?
            do {
                let pass = try await enterCard()
                used = pass
                return try await sendToCard(path, params, pass: pass)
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

    private func sendToCard(_ path: String, _ params: [String: String], pass: CardPass) async throws -> JSON {
        let params = params.merging(["openid": pass.openID]) { $1 }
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
