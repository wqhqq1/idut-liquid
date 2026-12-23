import UIKit
import WebKit

/// 开好单以后，把人带到微信或支付宝。学校给的是一个中转网页，由它叫起对应的应用，这里在屏幕外打开它。
@MainActor
final class PaymentDoor: NSObject {
    private let web = WKWebView.offscreen(agent: .campus)
    private var waiting: CheckedContinuation<Outcome, Never>?

    private enum Outcome { case opened, notInstalled, silent }

    /// 付款应用打开了返回 true。没装或者中转网页没反应返回 false。
    func open(_ door: RechargeOrder.Door) async -> Bool {
        UIApplication.shared.activeWindow?.addSubview(web)
        web.navigationDelegate = self
        defer { close() }
        switch door {
        case .address(let url):
            // 先试付完能直接回来的地址。微信不认的话中转网页不会有动静，再用学校原来的地址。
            let first = await wait(8) { self.load(PaymentApp.returning(url)) }
            if first != .silent { return first == .opened }
            return await wait(15) { self.load(url) } == .opened
        case .page(let html):
            return await wait(15) { self.web.loadHTMLString(html, baseURL: URL(string: SchoolClient.rechargePage)) } == .opened
        case .paid, .unknown:
            return true
        }
    }

    private func load(_ url: URL) {
        // 微信只认从学校网站过来的请求。
        var request = URLRequest(url: url)
        request.setValue("https://card.m.dlut.edu.cn/", forHTTPHeaderField: "Referer")
        web.load(request)
    }

    private func wait(_ seconds: Int, _ start: () -> Void) async -> Outcome {
        let timeout = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { finish(.silent) }
        }
        defer { timeout.cancel() }
        return await withCheckedContinuation {
            waiting = $0
            start()
        }
    }

    private func finish(_ outcome: Outcome) {
        waiting?.resume(returning: outcome)
        waiting = nil
    }

    private func close() {
        web.stopLoading()
        web.navigationDelegate = nil
        web.removeFromSuperview()
    }
}

extension PaymentDoor: WKNavigationDelegate {
    func webView(
        _ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url, let scheme = url.scheme?.lowercased(), !["http", "https", "about", "data", "blob"].contains(scheme) else {
            return decisionHandler(.allow)
        }
        decisionHandler(.cancel)
        // 中转网页自己过几秒也会打开付完要去的地址，这时还没付，不用理。
        guard !PaymentApp.isReturn(url) else { return }
        UIApplication.shared.open(PaymentApp.address(url, returningTo: AppLink.scheme), options: [:]) { [weak self] isOpen in
            self?.finish(isOpen ? .opened : .notInstalled)
        }
    }
}
