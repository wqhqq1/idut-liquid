import Foundation

extension SchoolClient {
    /// 体育平台的登录过期时，不经过网页重新登录，再读一次次数。小组件也能用。
    ///
    /// 先换掉 WebVPN 的登录，多数时候这样就够了；平台自己也不认时，再从学校的入口走一遍，拿新的令牌。
    /// 统一认证也过期时，用钥匙串里的密码登录。
    func renewSports(
        _ old: SportsPass, required: Int?, mark: @Sendable (String) -> Void = { _ in }
    ) async throws -> (count: SportsCount, pass: SportsPass) {
        guard let session else { throw SchoolError.needLogin("请先登录") }
        var pass = old
        do { try await passSportsGateway() } catch SchoolError.needLogin(let message) {
            mark("WebVPN 没认出学校的登录，先重新登录学校")
            guard await forceRenewal() else { throw SchoolError.needLogin(message) }
            try await passSportsGateway()
        }
        mark("重新登录了 WebVPN")
        let reader = SportsReader(transport: transport)
        pass.cookie = cookieHeader(for: pass.base)
        do { return (try await reader.count(with: pass, required: required, now: now()), pass.renewed) } catch SchoolError.needLogin(let message) {
            mark(message)
        }

        var pages = try await enterSports(&pass)
        if !pages.contains(where: SportsPlatform.isInside), await signInAgain() {
            mark("学校的入口没认出登录，重新登录学校后再进一次")
            try await passSportsGateway()
            pages = try await enterSports(&pass)
        }
        guard pages.contains(where: SportsPlatform.isInside) else { throw SchoolError.needLogin("学校的入口没把人带到体育平台") }
        mark("从学校的入口进了平台")
        guard let headers = try await sportsHeaders(pass, pages, session.studentNumber) else {
            throw SchoolError.needLogin(pass.recipe == nil ? "还不知道体育平台的令牌从哪来" : "体育平台没给新的令牌")
        }
        pass.headers = headers
        pass.cookie = cookieHeader(for: pass.base)
        let count = try await reader.count(with: pass, required: required, now: now())
        mark("平台给了新的登录")
        return (count, pass.renewed)
    }

    /// WebVPN 会用统一认证的票据登录，跳几次就好。旧的登录留着反而会被带去登录页，先不要了。
    private func passSportsGateway() async throws {
        dropCookies(of: "webvpn.dlut.edu.cn")
        let page = try await visit(SportsPlatform.gatewayLogin, agent: WebAgent.campus.userAgent).last
        guard page.url.absoluteString.hasPrefix(SportsPlatform.gateway), !page.url.path.hasPrefix("/login") else {
            throw SchoolError.needLogin("学校的 WebVPN 没认出登录状态")
        }
        guard page.status < 500 else { throw SchoolError.unavailable("学校的 WebVPN 暂时不可用（\(page.status)）") }
    }

    /// 从学校服务列表里的入口走进平台，返回一路上经过的网址。
    private func enterSports(_ pass: inout SportsPass) async throws -> [URL] {
        await renewKeyIfNeeded()
        if pass.entry == nil { pass.entry = SportsPlatform.entry(in: try await services()) }
        guard let entry = pass.entry else { throw SchoolError.unavailable("学校的服务里没找到体育平台的入口") }
        var address = entry.signedURL(verify: session?.verify), pages: [URL] = []
        for _ in 0..<4 {
            let trip = try await visit(SportsPlatform.tunneled(address), agent: WebAgent.campus.userAgent, fix: SportsPlatform.tunneled)
            pages += trip.pages
            guard !SportsPlatform.isInside(trip.last.url), let next = SportsRecipe.scriptedJump(in: trip.last.body),
                  let url = URL(string: next, relativeTo: trip.last.url)?.absoluteURL, url != trip.last.url else { break }
            address = url.absoluteString
        }
        return pages
    }

    private func sportsHeaders(_ pass: SportsPass, _ pages: [URL], _ studentNumber: String) async throws -> [String: String]? {
        guard let recipe = pass.recipe else { return SportsRecipe.guess(pages: pages, old: pass.headers) }
        guard let call = recipe.call else { return recipe.headers(pages: pages, reply: nil) }
        guard let request = SportsRecipe.request(call, pages: pages, userID: pass.userID, studentNumber: studentNumber, now: now()) else { return nil }
        let extra = [
            "Accept": "application/json, text/plain, */*", "X-Requested-With": "XMLHttpRequest",
            "Origin": SportsPlatform.gateway, "Referer": SportsPlatform.tunnel + "/mobilenew/"
        ]
        let reply = try await follow(request.address, post: request.post, agent: WebAgent.campus.userAgent, extra: extra)
        return recipe.headers(pages: pages, reply: reply.body)
    }
}
