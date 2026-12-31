import Observation
import UIKit
import WebKit

/// 一个网页的状态和学校网页需要的配合。
/// 容器接口（Whistle）和玉兰卡二次跳转的做法移植自 my-dut（GPL-3.0）的 ui/IosWebView.kt。
@MainActor
@Observable
final class WebPageController: NSObject {
    private(set) var isLoading = false
    private(set) var hasContent = false
    private(set) var progress = 0.0
    private(set) var canGoBack = false
    private(set) var canGoForward = false
    private(set) var url: URL?
    private(set) var problem: String?
    var showsBaths = false
    private(set) var agent: WebAgent
    /// 登录过期了，正在换新的登录状态。
    private(set) var isRenewing = false
    var notice: String?

    /// 换一份新的登录状态给网页，由外面接上。返回换好以后该打开的地址。
    @ObservationIgnored var renewLogin: (@MainActor (WKWebView, _ byPassword: Bool) async -> String?)?
    @ObservationIgnored private var renewals = 0
    @ObservationIgnored private var renewedAt = Date.distantPast
    /// 登录好以后还要接着打开的地址。
    @ObservationIgnored private var nextStops: [String] = []
    /// 显示过几页，用来等新的一页出来。
    @ObservationIgnored private var commits = 0
    /// 学校网页说没有权限看这一页，多半是登录过期了。
    @ObservationIgnored private var isRefused = false
    /// 停在 WebVPN 的首页时，替用户再打开原来的地址，最多几次。用户自己点过链接以后就不管了。
    @ObservationIgnored private var gatewayRounds = 0
    @ObservationIgnored private var hasTapped = false
    /// 用户自己在网页里点了退出，就不替他登录回来。
    @ObservationIgnored private var hasSignedOut = false

    @ObservationIgnored let web: WKWebView
    @ObservationIgnored private let route: WebRoute
    @ObservationIgnored private var observers: [NSKeyValueObservation] = []
    @ObservationIgnored private var searchesCardPage: Bool
    @ObservationIgnored private var address: String
    /// 只在用户主动录制时才有。
    @ObservationIgnored private(set) var recorder: PageRecorder?

    init(route: WebRoute, recorder: PageRecorder? = nil) {
        self.recorder = recorder
        self.route = route
        agent = route.agent
        address = route.url
        searchesCardPage = route.cardPage != nil
        let configuration = WebSession.configuration()
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.containerScript, injectionTime: .atDocumentStart, forMainFrameOnly: false)
        )
        recorder?.attach(to: configuration)
        web = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        configuration.userContentController.add(MessageRelay(self), name: "idutWhistle")
        web.customUserAgent = agent.userAgent
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        observers = [
            web.observe(\.isLoading) { [weak self] _, _ in Task { @MainActor in self?.sync() } },
            web.observe(\.estimatedProgress) { [weak self] _, _ in Task { @MainActor in self?.sync() } },
            web.observe(\.canGoBack) { [weak self] _, _ in Task { @MainActor in self?.sync() } },
            web.observe(\.canGoForward) { [weak self] _, _ in Task { @MainActor in self?.sync() } },
            web.observe(\.url) { [weak self] _, _ in Task { @MainActor in self?.sync() } }
        ]
    }

    private func sync() {
        isLoading = web.isLoading
        progress = web.estimatedProgress
        canGoBack = web.canGoBack
        canGoForward = web.canGoForward
        url = web.url
    }

    func start(_ address: String) {
        guard web.url == nil else { return }
        self.address = address
        if let page = route.page {
            // 银行付款的中转网页，打开后自己提交。
            web.loadHTMLString(page, baseURL: URL(string: route.pageAddress))
            return
        }
        guard let url = URL(string: address) else {
            problem = "网页地址无效，无法打开。"
            return
        }
        web.load(URLRequest(url: url))
    }

    func reload() {
        problem = nil
        if web.url == nil { start(address) } else { web.reload() }
    }

    /// 中途打开记录。这一页从下一次跳转起记全，已经走过的只有地址。
    func record(with recorder: PageRecorder) {
        self.recorder = recorder
        recorder.attach(to: web.configuration)
        let past = web.backForwardList.backList.map(\.url.absoluteString) + [web.url?.absoluteString ?? "空白页"]
        recorder.note("从这一页开始记", "\(route.title)\n" + past.joined(separator: "\n"))
    }

    /// 登录状态有没有，看 Cookie 的名字就知道，不记内容。
    private func noteCookies() async {
        guard let recorder, recorder.isBrief else { return }
        let cookies = await web.configuration.websiteDataStore.httpCookieStore.allCookies().filter { $0.domain.hasSuffix("dlut.edu.cn") }
        recorder.note("现有 Cookie 的名字", cookies.map { "\($0.domain) \($0.name)" }.sorted().joined(separator: "\n"))
    }

    func goBack() { web.goBack() }
    func goForward() { web.goForward() }

    func switchAgent() {
        agent = agent == .desktop ? .campus : .desktop
        web.customUserAgent = agent.userAgent
        web.reload()
    }

    func close() {
        web.stopLoading()
        observers = []
        renewLogin = nil
        web.configuration.userContentController.removeAllScriptMessageHandlers()
    }

    // MARK: 登录过期

    /// 登录状态有效时，登录页会马上自己跳走，停在上面就是过期了。
    private func checkLogin() async {
        let isRefused = isRefused
        if let stopped = web.url, !hasTapped, !hasSignedOut, gatewayRounds < 4, let stops = LoginPage.stops(atGateway: stopped, to: address) {
            gatewayRounds += 1
            recorder?.note("停在 WebVPN", "接着打开原来的地址")
            nextStops = stops
            return continueToNextStop()
        }
        guard let stopped = web.url, isRefused || LoginPage.matches(stopped) else { return continueToNextStop() }
        guard renewLogin != nil, !isRenewing, !hasSignedOut else { return }
        try? await Task.sleep(for: .seconds(2))
        guard !isRenewing, !web.isLoading, web.url == stopped else { return }
        if Date.now.timeIntervalSince(renewedAt) > 600 { renewals = 0 }
        // 刚换过还说没有权限，那就是真的不让看，照实显示。
        if isRefused, renewals > 0 { return }
        isRenewing = true
        await renew(from: stopped)
        isRenewing = false
    }

    /// 先续期，还不行就用保存的密码登录，各试一次，不来回折腾。
    private func renew(from stopped: URL) async {
        while renewals < 2, let renewLogin {
            let address = await renewLogin(web, renewals > 0)
            renewals += 1
            renewedAt = .now
            guard let address else {
                renewals = 2
                break
            }
            recorder?.note("登录过期", "已经换新，重新打开")
            self.address = address
            nextStops = LoginPage.way(from: stopped, to: address)
            let start = commits, goal = commits + nextStops.count
            continueToNextStop()
            for _ in 0..<40 {
                try? await Task.sleep(for: .milliseconds(250))
                if web.isLoading || commits == start { continue }
                if commits >= goal || isAtLogin { break }
            }
            guard isAtLogin else { return }
            // 统一认证有时先露一下登录页再跳走。
            try? await Task.sleep(for: .seconds(1.5))
            guard isAtLogin, !web.isLoading else { return }
        }
        notice = "登录已过期，请在此页登录，或前往“我的”重新登录"
    }

    private var isAtLogin: Bool { web.url.map(LoginPage.matches) ?? false }

    private func continueToNextStop() {
        guard !nextStops.isEmpty, let url = URL(string: nextStops.removeFirst()) else { return }
        web.load(URLRequest(url: url))
    }

    // MARK: 玉兰卡子页面

    /// 充值、付款码这些页面的地址里带有临时参数，只能从卡系统首页里找到真实入口再跳过去。
    private func findCardPage() async {
        guard searchesCardPage, let target = route.cardPage?.rawValue, web.url?.host == "card.m.dlut.edu.cn" else { return }
        searchesCardPage = false
        for _ in 0..<8 {
            if route.cardPage == .baths, web.url?.scheme == "https" {
                if web.url.map(SchoolService.isBathPage) == true { return }
                if let input = await web.text(from: "document.getElementById('openid')?.outerHTML"),
                   let url = CardPass(home: input)?.bathURL {
                    web.load(URLRequest(url: url))
                    return
                }
            }
            if let found = await web.text(from: Self.linkScript(target)), let url = URL(string: found),
               url.scheme?.hasPrefix("http") == true, route.cardPage != .baths || SchoolService.isBathPage(url) {
                web.load(URLRequest(url: url))
                return
            }
            try? await Task.sleep(for: .milliseconds(700))
            guard web.url?.host == "card.m.dlut.edu.cn" else { return }
        }
        notice = "未找到“\(route.title)”入口，请在玉兰卡首页中选择"
    }

    private static func linkScript(_ target: String) -> String {
        """
        (function() {
          function hit(root) {
            try {
              var nodes = root.querySelectorAll('a[href], [data-url], [data-href], [onclick]');
              for (var i = 0; i < nodes.length; i++) {
                var n = nodes[i];
                var raw = n.href || n.getAttribute('data-url') || n.getAttribute('data-href') || n.getAttribute('onclick') || '';
                var m = raw.match(/[^"'\\s<>()]*\(target)[^"'\\s<>()]*/);
                if (m && m[0]) return new URL(m[0], location.href).href;
              }
              var html = ((root.documentElement || root).innerHTML || '').replace(/&amp;/g, '&');
              var found = html.match(/[^"'\\s<>()]*\(target)[^"'\\s<>()]*/);
              if (found && found[0]) return new URL(found[0], location.href).href;
            } catch (e) {}
            return '';
          }
          var direct = hit(document);
          if (direct) return direct;
          var frames = document.querySelectorAll('iframe');
          for (var j = 0; j < frames.length; j++) {
            try { var nested = hit(frames[j].contentDocument); if (nested) return nested; } catch (e) {}
          }
          return '';
        })();
        """
    }

    // MARK: 学校 App 的网页接口

    /// 玉兰卡网页会调用学校 App 提供的接口，这里接住常用的几个，其余明确告诉网页不支持。
    private static let containerScript = """
    (function() {
      if (location.hostname !== 'card.m.dlut.edu.cn' || window.__idutWhistle) return;
      window.__idutWhistle = true;
      var proxy = {
        issueCommand: function(id, name, paras) {
          var text = typeof paras === 'string' ? paras : JSON.stringify(paras == null ? {} : paras);
          window.webkit.messageHandlers.idutWhistle.postMessage(JSON.stringify({id: String(id), name: String(name), paras: text}));
        },
        configApp: function() { return true; },
        debugOut: function() {}
      };
      window.__nativeWhistleProxy = proxy;
      window.JSNativeProxy = proxy;
    })();
    """

    fileprivate func handleContainer(_ body: String) {
        recorder?.note("容器接口", body)
        guard let command = JSON(text: body), let id = command["id"].string, let name = command["name"].string else { return }
        let params = command["paras"].string.flatMap { JSON(text: $0) }
        let supported: Set<String> = ["checkJsApi", "getVersion", "notifyUser"]
        switch name {
        case "getVersion":
            reply(id, ["whistle_version": WebAgent.containerVersion, "version": WebAgent.containerVersion])
        case "checkJsApi":
            let names = params?["jsApiList"].array?.compactMap(\.string)
                ?? params?["jsApiList"].string?.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } ?? []
            reply(id, ["checkResult": Dictionary(names.map { ($0, supported.contains($0)) }, uniquingKeysWith: { $1 })])
        case "notifyUser":
            if let text = params?["toast"].string { notice = text }
            reply(id, [:])
        default:
            send("__onCommandFailCallback", id, ["message": "当前版本暂不支持"])
        }
    }

    private func reply(_ id: String, _ payload: [String: Any]) { send("__onCommandSuccessCallback", id, payload) }

    private func send(_ callback: String, _ id: String, _ payload: [String: Any]) {
        guard let text = JSON.encode(payload), let arguments = JSON.encode([id, text]) else { return }
        web.evaluateJavaScript("window.Whistle && Whistle.\(callback) && Whistle.\(callback).apply(Whistle, \(arguments));", completionHandler: nil)
    }
}

/// WebKit 会一直强引用消息接收者，中间隔一层才能正常释放。
private final class MessageRelay: NSObject, WKScriptMessageHandler {
    weak var owner: WebPageController?
    init(_ owner: WebPageController) { self.owner = owner }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        if let body = message.body as? String { owner?.handleContainer(body) }
    }
}

extension WebPageController: WKNavigationDelegate {
    func webView(
        _ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        let inside: Set<String> = ["http", "https", "about", "data", "blob", "javascript"]
        if navigationAction.targetFrame?.isMainFrame ?? true, let url = navigationAction.request.url {
            // 录制和从原生页主动打开网页版时，保留校方页面，避免来回跳转。
            if SchoolService.isBathPage(url), route.cardPage != .baths, route.page == nil,
               recorder == nil, webView.url?.host == "card.m.dlut.edu.cn", navigationAction.request.httpMethod == "GET" {
                decisionHandler(.cancel)
                showsBaths = true
                return
            }
            recorder?.note("跳转", "\(navigationAction.request.httpMethod ?? "GET") \(url.absoluteString)")
            if url.path.lowercased().contains("logout") { hasSignedOut = true }
            if [.linkActivated, .backForward].contains(navigationAction.navigationType) { hasTapped = true }
        }
        guard let url = navigationAction.request.url, let scheme = url.scheme?.lowercased(), !inside.contains(scheme) else {
            return decisionHandler(.allow)
        }
        // 支付宝、微信这类链接交给系统打开对应的应用。
        decisionHandler(.cancel)
        UIApplication.shared.open(PaymentApp.address(url, returningTo: AppLink.scheme), options: [:]) { [weak self] opened in
            if !opened { self?.notice = "没有可打开此链接的应用" }
        }
    }

    func webView(
        _ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationResponsePolicy) -> Void
    ) {
        if navigationResponse.isForMainFrame {
            let status = (navigationResponse.response as? HTTPURLResponse)?.statusCode
            recorder?.note("网页回应", "\(status ?? 0) \(navigationResponse.response.url?.absoluteString ?? "")")
            isRefused = (status == 401 || status == 403) && navigationResponse.response.url?.host?.hasSuffix(".dlut.edu.cn") == true
        }
        decisionHandler(navigationResponse.canShowMIMEType ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation?) {
        problem = nil
        hasContent = true
        commits += 1
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation?) {
        recorder?.note("页面打开", web.url?.absoluteString ?? "")
        web.evaluateJavaScript("window.Whistle && Whistle.__onReady && Whistle.__onReady();", completionHandler: nil)
        Task { await noteCookies() }
        Task { await findCardPage() }
        Task { await checkLogin() }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation?, withError error: Error) {
        // 点了停止，或网页自己换了地址，都不算失败。
        let code = (error as NSError).code
        recorder?.note("打开失败", "\(code) \(error.localizedDescription)")
        guard code != NSURLErrorCancelled, code != 102 else { return }
        problem = "网页没有响应。部分服务需要连接校园网。"
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }
}

extension WebPageController: WKUIDelegate {
    /// 网页想开新窗口时，直接在当前页打开。
    func webView(
        _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if navigationAction.targetFrame == nil { webView.load(navigationAction.request) }
        return nil
    }

    func webView(
        _ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor @Sendable () -> Void
    ) {
        recorder?.note("网页提示", message)
        present(message, actions: [("好", .default, { completionHandler() })], fallback: { completionHandler() })
    }

    func webView(
        _ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor @Sendable (Bool) -> Void
    ) {
        recorder?.note("网页询问", message)
        let answer: (Bool) -> Void = { [recorder] agreed in
            recorder?.note("回答", agreed ? "确定" : "取消")
            completionHandler(agreed)
        }
        present(message, actions: [("取消", .cancel, { answer(false) }), ("确定", .default, { answer(true) })],
                fallback: { completionHandler(false) })
    }

    private func present(_ message: String, actions: [(String, UIAlertAction.Style, () -> Void)], fallback: () -> Void) {
        // 不显示提示框也必须回应，否则 WebKit 会让应用崩溃。
        guard let host = UIApplication.shared.topController else { return fallback() }
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        for (title, style, action) in actions {
            alert.addAction(UIAlertAction(title: title, style: style) { _ in action() })
        }
        host.present(alert, animated: true)
    }
}
