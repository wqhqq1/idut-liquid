import UIKit
import WebKit

/// 在屏幕外打开玉兰卡首页，等它登录完，把首页内容拿回来。
@MainActor
final class CardDoor {
    private let web = WKWebView.offscreen(agent: .campus)

    func open() async throws -> String {
        guard let url = URL(string: SchoolLinks.cardHome) else { throw SchoolError.unavailable("地址无效") }
        UIApplication.shared.activeWindow?.addSubview(web)
        defer {
            web.stopLoading()
            web.removeFromSuperview()
        }
        web.load(URLRequest(url: url))
        for _ in 0..<30 {
            try await Task.sleep(for: .milliseconds(500))
            if web.url?.host == "card.m.dlut.edu.cn", let home = await web.text(from: "document.documentElement.outerHTML"), CardPass(home: home) != nil {
                return home
            }
        }
        throw SchoolError.unavailable("没能进入学校的玉兰卡系统，请稍后重试，或先打开网页版")
    }
}
