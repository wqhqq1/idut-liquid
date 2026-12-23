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
        let reader = SportsReader(transport: transport)
        func read(_ route: SportsRoute) async throws -> (count: SportsCount, pass: SportsPass) {
            pass.cookie = cookieHeader(for: pass.base)
            pass.campusCookie = cookieHeader(for: SportsPlatform.campus + "/")
            return (try await reader.count(with: pass, required: required, now: now(), route: route), pass.renewed)
        }

        do { try await passSportsGateway() } catch SchoolError.needLogin(let message) {
            mark("WebVPN 登录已失效，正在重新登录学校账号")
            guard await forceRenewal() else { throw SchoolError.needLogin(message) }
            try await passSportsGateway()
        }
        mark("已重新登录 WebVPN")
        do { return try await read(.tunnel) } catch SchoolError.needLogin(let message) { mark(message) }

        let route = await sportsRoute()
        if route == .campus {
            mark("处于校园网，直接连接体育平台")
            do { return try await read(route) } catch SchoolError.needLogin(let message) { mark(message) }
        }

        var pages = try await enterSports(&pass, route)
        if !pages.contains(where: SportsPlatform.isInside), await signInAgain() {
            mark("学校入口登录已失效，重新登录后再次进入")
            if route == .tunnel { try await passSportsGateway() }
            pages = try await enterSports(&pass, route)
        }
        guard pages.contains(where: SportsPlatform.isInside) else { throw SchoolError.needLogin("未能从学校入口进入体育平台") }
        mark("已从学校入口进入平台")
        guard let headers = try await sportsHeaders(pass, pages, session.studentNumber, route) else {
            throw SchoolError.needLogin(pass.recipe == nil ? "尚未记录体育平台的令牌来源" : "体育平台未返回新令牌")
        }
        pass.headers = headers
        let found = try await read(route)
        mark("体育平台登录已更新")
        return found
    }

    /// 现在该怎么连体育平台。先看 WebVPN 肯不肯转发，看不出来再试试校内地址连不连得上。
    func sportsRoute() async -> SportsRoute {
        let page = "/mobilenew/", agent = WebAgent.campus.userAgent
        if let url = URL(string: SportsPlatform.tunnel + page) {
            var headers = ["User-Agent": agent]
            headers["Cookie"] = cookieHeader(for: url.absoluteString)
            if let reply = try? await transport.send(HTTPRequest(url: url, headers: headers, timeout: 8)) {
                if SportsPlatform.leadsToCampus(reply) { return .campus }
                if reply.isSuccess { return .tunnel }
            }
        }
        // 在校外连这个地址不会有回应，所以不多等。
        guard let url = URL(string: SportsPlatform.campus + page) else { return .tunnel }
        guard let reply = try? await transport.send(HTTPRequest(url: url, headers: ["User-Agent": agent], timeout: 4)) else { return .tunnel }
        // 酒店这类网络会替所有地址回话，把人带去它自己的登录页，不能算连上了。
        return reply.status < 500 && reply.destination.map(SportsPlatform.isDirect) ?? true ? .campus : .tunnel
    }

    /// WebVPN 会用统一认证的票据登录，跳几次就好。旧的登录留着反而会被带去登录页，先不要了。
    private func passSportsGateway() async throws {
        dropCookies(of: "webvpn.dlut.edu.cn")
        let page = try await visit(SportsPlatform.gatewayLogin, agent: WebAgent.campus.userAgent).last
        guard page.url.absoluteString.hasPrefix(SportsPlatform.gateway), !page.url.path.hasPrefix("/login") else {
            throw SchoolError.needLogin("WebVPN 登录已失效")
        }
        guard page.status < 500 else { throw SchoolError.unavailable("WebVPN 暂时不可用（\(page.status)）") }
    }

    /// 从学校服务列表里的入口走进平台，返回一路上经过的网址。
    private func enterSports(_ pass: inout SportsPass, _ route: SportsRoute) async throws -> [URL] {
        await renewKeyIfNeeded()
        if pass.entry == nil { pass.entry = SportsPlatform.entry(in: try await services()) }
        guard let entry = pass.entry else { throw SchoolError.unavailable("服务列表中未找到体育平台入口") }
        var address = entry.signedURL(verify: session?.verify), pages: [URL] = []
        for _ in 0..<4 {
            let trip = try await visit(route.address(address), agent: WebAgent.campus.userAgent, fix: route.address)
            pages += trip.pages
            guard !SportsPlatform.isInside(trip.last.url), let next = SportsRecipe.scriptedJump(in: trip.last.body),
                  let url = URL(string: next, relativeTo: trip.last.url)?.absoluteURL, url != trip.last.url else { break }
            address = url.absoluteString
        }
        return pages
    }

    private func sportsHeaders(_ pass: SportsPass, _ pages: [URL], _ studentNumber: String, _ route: SportsRoute) async throws -> [String: String]? {
        guard let recipe = pass.recipe else { return SportsRecipe.guess(pages: pages, old: pass.headers) }
        guard let call = recipe.call else { return recipe.headers(pages: pages, reply: nil) }
        guard let request = SportsRecipe.request(call, pages: pages, userID: pass.userID, studentNumber: studentNumber, now: now()) else { return nil }
        let extra = [
            "Accept": "application/json, text/plain, */*", "X-Requested-With": "XMLHttpRequest",
            "Origin": route.origin, "Referer": route.referer
        ]
        let reply = try await follow(route.address(request.address), post: request.post, agent: WebAgent.campus.userAgent, extra: extra)
        return recipe.headers(pages: pages, reply: reply.body)
    }
}
