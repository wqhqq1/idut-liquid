import Foundation

/// 网络自助：本月流量和网费余额。请求和学校网页自己的程序一致。
extension SchoolClient {
    private static let networkHost = "https://lightapp.m.dlut.edu.cn"

    func networkUsage() async throws -> NetworkUsage {
        guard session != nil else { throw SchoolError.needLogin("请先登录") }
        await renewKeyIfNeeded()
        let stuck = "没能进入学校的网络自助，请稍后重试，或先打开网页版"
        do {
            // 出错时重新进一次；还不行就用保存的密码重新登录。
            return try await retrying(.network) { _ in
                hasNetworkHelp = false
                return true
            } _: {
                if !hasNetworkHelp { hasNetworkHelp = try await enterNetworkHelp() }
                if hasNetworkHelp, let usage = try await requestUsage() { return usage }
                hasNetworkHelp = false
                throw SchoolError.needLogin(stuck)
            }
        } catch SchoolError.needLogin { throw SchoolError.unavailable(stuck) }
    }

    /// 网页那边已经进去了，直接接着用它的登录状态。
    func adoptNetworkHelp() { hasNetworkHelp = true }

    private func enterNetworkHelp() async throws -> Bool {
        let page = try await enter(SchoolLinks.networkHelp) { $0.url.path.hasPrefix("/nethelp") }
        return page.url.host == "lightapp.m.dlut.edu.cn" && page.url.path.hasPrefix("/nethelp")
    }

    /// 返回空就是没认出登录状态。
    private func requestUsage() async throws -> NetworkUsage? {
        guard let holder = session?.studentNumber else { return nil }
        let response = try await follow(
            "\(Self.networkHost)/api/nethelp/internetselfhelpdata/getUserInfoByAccount?stu_code=\(FormEncoding.encode(holder))",
            agent: WebAgent.campus.userAgent, extra: ["Referer": Self.networkHost + "/nethelp"]
        )
        if response.status >= 500 { throw SchoolError.unavailable("学校的网络自助暂时不可用（\(response.status)），请稍后重试") }
        guard response.isSuccess, let root = JSON(text: response.body), root["errcode"].int == 0 else { return nil }
        guard let usage = NetworkUsage.parse(root["data"]["result"], now: now()) else {
            throw SchoolError.unavailable("学校的网络自助没有返回流量，请稍后重试")
        }
        return usage
    }
}
