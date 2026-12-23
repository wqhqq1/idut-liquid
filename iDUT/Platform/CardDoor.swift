import UIKit
import WebKit

/// 在屏幕外打开学校的一个入口，等它自己登录完。
@MainActor
private final class HiddenPage {
    private let web = WKWebView.offscreen(agent: .campus)

    /// 每半秒看一次到了没有，`check` 给出结果就算到了。十五秒还没到就返回空。
    func open<Value>(_ address: String, check: (WKWebView) async -> Value?) async throws -> Value? {
        guard let url = URL(string: address) else { throw SchoolError.unavailable("地址无效") }
        UIApplication.shared.activeWindow?.addSubview(web)
        defer {
            web.stopLoading()
            web.removeFromSuperview()
        }
        web.load(URLRequest(url: url))
        for _ in 0..<30 {
            try await Task.sleep(for: .milliseconds(500))
            if let value = await check(web) { return value }
        }
        return nil
    }
}

/// 打开玉兰卡首页，把首页内容拿回来。
@MainActor
struct CardDoor {
    func open() async throws -> String {
        let home = try await HiddenPage().open(SchoolLinks.cardHome) { web -> String? in
            guard web.url?.host == "card.m.dlut.edu.cn", let home = await web.text(from: "document.documentElement.outerHTML"), CardPass(home: home) != nil else { return nil }
            return home
        }
        guard let home else { throw SchoolError.unavailable("没能进入学校的玉兰卡系统，请稍后重试，或先打开网页版") }
        return home
    }
}

/// 打开网络自助，留下它的登录状态。
@MainActor
struct NetworkDoor {
    func open() async throws {
        let isInside = try await HiddenPage().open(SchoolLinks.networkHelp) { web -> Bool? in
            guard web.url?.host == "lightapp.m.dlut.edu.cn", web.url?.path.hasPrefix("/nethelp") == true, !web.isLoading else { return nil }
            return true
        }
        guard isInside == true else { throw SchoolError.unavailable("没能进入学校的网络自助，请稍后重试，或先打开网页版") }
    }
}
