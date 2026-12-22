import UIKit
import WebKit

/// 开好单以后，把人带到微信或支付宝。学校给的是一个中转网页，由它叫起对应的应用，这里在屏幕外打开它。
@MainActor
final class PaymentDoor: NSObject {
    private let web = WKWebView.offscreen(agent: .campus)
    private var opened: CheckedContinuation<Bool, Never>?

    /// 付款应用打开了返回 true。没装或者中转网页没反应返回 false。
    func open(_ door: RechargeOrder.Door) async -> Bool {
        UIApplication.shared.activeWindow?.addSubview(web)
        web.navigationDelegate = self
        switch door {
        case .address(let url):
            // 微信只认从学校网站过来的请求。
            var request = URLRequest(url: url)
            request.setValue("https://card.m.dlut.edu.cn/", forHTTPHeaderField: "Referer")
            web.load(request)
        case .page(let html):
            web.loadHTMLString(html, baseURL: URL(string: SchoolClient.rechargePage))
        }
        let timeout = Task {
            try? await Task.sleep(for: .seconds(15))
            if !Task.isCancelled { finish(false) }
        }
        let result = await withCheckedContinuation { opened = $0 }
        timeout.cancel()
        close()
        return result
    }

    private func finish(_ result: Bool) {
        opened?.resume(returning: result)
        opened = nil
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
        UIApplication.shared.open(PaymentApp.address(url, returningTo: AppLink.scheme), options: [:]) { [weak self] isOpen in self?.finish(isOpen) }
    }
}
