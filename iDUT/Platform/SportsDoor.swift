import UIKit
import WebKit

/// 体育平台没有开放登录接口，只能像学校 App 那样打开它的网页：先过 WebVPN，再从学校给的入口进去，
/// 等平台自己的网页发出带凭据的请求，再用同一份凭据读次数。整个过程在屏幕外完成。
/// 步骤移植自 my-dut（GPL-3.0）的 ui/IosSportsWebScreen.kt 和 ui/IosWebView.kt。
@MainActor
final class SportsDoor: NSObject {
    private let web: WKWebView
    /// 每走一步就告诉外面，好知道没读到时卡在哪里。
    private let mark: (String) -> Void
    /// 登录时经过的网址和网页发过的请求，用来看出令牌从哪来，记下来给小组件自己登录用。
    private var pages: [URL] = []
    var trail: String { pages.map(\.absoluteString).joined(separator: "\n") }
    private var calls: [SportsCall] = []
    private var route: SportsRoute
    /// 刚打开、还没有内容出来的 WebVPN 网页。
    private var opening: URL?
    private static let channel = "idutSports"

    init(route: SportsRoute, mark: @escaping (String) -> Void) {
        self.route = route
        self.mark = mark
        web = .offscreen(agent: .campus, script: Self.script)
        super.init()
        web.navigationDelegate = self
    }

    /// `entry` 是学校服务列表里通往体育平台的那一项，`verify` 是当前令牌。
    func read(entry: SchoolService?, verify: String?, studentNumber: String, now: Date) async throws -> (count: SportsCount, pass: SportsPass) {
        UIApplication.shared.activeWindow?.addSubview(web)
        let channel = web.configuration.userContentController
        channel.add(self, name: Self.channel)
        defer {
            channel.removeScriptMessageHandler(forName: Self.channel)
            web.stopLoading()
            web.navigationDelegate = nil
            web.removeFromSuperview()
        }
        do {
            if route == .tunnel {
                try await passGateway()
                mark("过了 WebVPN")
            } else { mark("在校园网里，直接连体育平台") }
            try await reachPlatform(entry.map { $0.signedURL(verify: verify) } ?? SportsPlatform.runPage)
            mark(entry == nil ? "没找到学校的入口，直接进了平台" : "从学校的入口进了平台")
            let seen = try await waitForRequest()
            mark("平台给出了数据")
            var found = try await count(seen, userID: studentNumber, now: now)
            found.pass.entry = entry
            found.pass.isExamined = true
            found.pass.recipe = .learn(
                pages: pages, calls: calls, headers: found.pass.headers, userID: found.pass.userID, studentNumber: studentNumber, now: now
            )
            mark(found.pass.recipe.map { $0.call == nil ? "记下了令牌在网址里" : "记下了令牌从哪个接口来" } ?? "没看出令牌从哪来")
            return found
        } catch {
            mark("停在 " + SportsAttempt.place(web.url))
            throw error
        }
    }

    private func load(_ address: String) {
        guard let url = URL(string: address) else { return }
        opening = url
        web.load(URLRequest(url: url))
    }

    /// WebVPN 会用统一认证的票据自己登录，跳几次就好。
    private func passGateway() async throws {
        load(SportsPlatform.gatewayLogin)
        var loginSightings = 0
        for _ in 0..<40 {
            try await Task.sleep(for: .milliseconds(500))
            guard let url = web.url, !web.isLoading else { continue }
            if url.absoluteString.hasPrefix(SportsPlatform.gateway), !url.path.hasPrefix("/login") { return }
            loginSightings += 1
            if loginSightings >= 12 { throw SchoolError.needLogin("学校的 WebVPN 没认出登录状态，请重新登录") }
        }
        throw SchoolError.unavailable("学校的 WebVPN 没有响应，请稍后重试")
    }

    private func reachPlatform(_ entry: String) async throws {
        let address = route.address(entry)
        load(address)
        var stays = 0, rounds = 0
        for attempt in 0..<60 {
            try await Task.sleep(for: .milliseconds(500))
            guard let url = web.url else { continue }
            if SportsPlatform.isInside(url) { return }
            // WebVPN 登录好以后会自己跳回首页，正好盖掉去平台的那一下。停在它那里就再走一次。
            let stops = web.isLoading ? nil : LoginPage.stops(atGateway: url, to: address)
            stays = stops == nil ? 0 : stays + 1
            if stays >= 2, rounds < 6, let next = stops?.first {
                (stays, rounds) = (0, rounds + 1)
                mark("停在 WebVPN 自己的页面，再走第 \(rounds) 次")
                load(next)
            } else if attempt == 34 {
                // 学校给的入口没把人带到时，直接去长跑页面。
                load(route.address(SportsPlatform.runPage))
            }
        }
        throw SchoolError.unavailable("体育平台一直没打开，请稍后重试")
    }

    /// 平台首页不会读长跑数据，要转到长跑页面才会带着凭据发请求。
    private func waitForRequest() async throws -> JSON {
        var loginSightings = 0
        for attempt in 0..<30 {
            try await Task.sleep(for: .milliseconds(700))
            let seen = await web.text(from: "JSON.stringify(window.__idutSports || {})").flatMap { JSON(text: $0) }
            if let url = web.url, url != pages.last { pages.append(url) }
            if let seen, seen["headers"].object?.isEmpty == false, seen["replies"][SportsPlatform.rule].exists || attempt > 20 { return seen }
            if web.url?.fragment?.contains("ogin") == true {
                // 平台的登录页不会自己变，看准了就从头再来，不在这里干等。
                loginSightings += 1
                if loginSightings >= 7 { throw SchoolError.unavailable("体育平台没认出登录状态，请再试一次") }
                continue
            }
            // 刚进来时平台还在换登录状态，太早转去长跑页面会被它打回登录页。
            if attempt >= 4, attempt % 5 == 4, !web.isLoading {
                _ = await web.text(from: "if (!/extExercise/.test(location.hash)) location.hash = '#/extExercise'; ''")
            }
        }
        throw SchoolError.unavailable("体育平台没有给出数据，请稍后重试")
    }

    private func count(_ seen: JSON, userID: String, now: Date) async throws -> (count: SportsCount, pass: SportsPass) {
        let rule = seen["replies"][SportsPlatform.rule].string.flatMap { SportsPlatform.count(rule: $0, now: now) }
        let headers = (seen["headers"].object ?? [:]).compactMapValues { $0 as? String }
        let userID = seen["user"].string ?? userID
        let usual = ["/mobile/", "/", "/mobilenew/"].map { route.address(SportsPlatform.tunnel + $0) }
        var known: Set<String> = []
        let bases = ([seen["base"].string].compactMap { $0 } + usual).filter { known.insert($0).inserted }
        for base in bases {
            let text = await ask(base + SportsPlatform.results, headers, SportsPlatform.body(userID: userID))
            if let count = SportsPlatform.count(results: text, required: rule?.required, now: now) {
                return (count, await pass(base, headers, userID))
            }
        }
        guard let rule else { throw SchoolError.unavailable("体育平台没有给出打卡次数，请稍后重试") }
        return (rule, await pass(bases[0], headers, userID))
    }

    private func pass(_ base: String, _ headers: [String: String], _ userID: String) async -> SportsPass {
        var jar = CookieJar()
        for cookie in await WebSession.pull(from: web) { jar.store(cookie) }
        func header(_ address: String) -> String? { URL(string: address).flatMap { jar.header(for: $0) } }
        let base = SportsPlatform.tunneled(base)
        return SportsPass(base: base, headers: headers, userID: userID, cookie: header(base) ?? "", campusCookie: header(SportsPlatform.direct(base)))
    }

    /// 让平台自己的网页去问，登录状态和它平时的请求完全一样。
    private func ask(_ url: String, _ headers: [String: String], _ body: String) async -> String {
        await withCheckedContinuation { continuation in
            web.callAsyncJavaScript(Self.request, arguments: ["url": url, "headers": headers, "body": body], in: nil, in: .page) { result in
                continuation.resume(returning: (try? result.get()) as? String ?? "")
            }
        }
    }

    private static let request = """
    return await new Promise(function(done) {
      var xhr = new XMLHttpRequest();
      xhr.open('POST', url);
      xhr.timeout = 15000;
      xhr.setRequestHeader('Content-Type', 'application/json;charset=UTF-8');
      for (var name in headers) xhr.setRequestHeader(name, headers[name]);
      xhr.onloadend = function() { done(xhr.responseText || ''); };
      xhr.send(body);
    });
    """

    /// 平台的网页里写死了校内地址，在校外要换成 WebVPN 的。顺便记下它发请求时带的凭据和长跑接口的回应。
    private static let script = """
    (function() {
      if (window.__idutSports) return;
      var seen = window.__idutSports = {headers: {}, base: null, user: null, replies: {}};
      var direct = /^https?:\\/\\/202\\.118\\.65\\.138(:8081)?(?=\\/|$)/i;
      function fix(url) {
        var tunnel = location.pathname.match(/^\\/https?(-\\d+)?\\/[0-9a-f]{32,}/i);
        return typeof url === 'string' && tunnel ? url.replace(direct, location.origin + tunnel[0]) : url;
      }
      function api(url) { return String(url).match(/^(.*?\\/)((?:extExercise|crmTesult)\\/\\w+)/); }
      function note(url, headers, body) {
        var hit = api(url);
        for (var name in headers) if (/^(authorization|token|tokenmobile|x-token|satoken)$/i.test(name) && headers[name]) seen.headers[name] = String(headers[name]);
        if (hit) seen.base = new URL(hit[1], location.href).href;
        try { var user = JSON.parse(body).userId; if (user) seen.user = String(user); } catch (e) {}
      }
      function keep(url, text) { var hit = api(url); if (hit) seen.replies[hit[2]] = String(text).slice(0, 60000); }
      function report(info, body, text) {
        try {
          var token = Object.keys(info.headers).some(function(name) { return /token|authorization/i.test(name) && info.headers[name]; });
          if (String(text).length > 30000) return;
          window.webkit.messageHandlers.idutSports.postMessage({
            address: new URL(info.url, location.href).href, method: info.method || 'GET',
            body: body == null ? '' : String(body), reply: String(text), hasToken: token, page: location.href
          });
        } catch (e) {}
      }
      var open = XMLHttpRequest.prototype.open, set = XMLHttpRequest.prototype.setRequestHeader, send = XMLHttpRequest.prototype.send;
      XMLHttpRequest.prototype.open = function(method, url) {
        var parts = Array.prototype.slice.call(arguments);
        parts[1] = fix(url);
        this.__idut = {url: parts[1], method: String(method), headers: {}};
        return open.apply(this, parts);
      };
      XMLHttpRequest.prototype.setRequestHeader = function(name, value) {
        if (this.__idut) this.__idut.headers[name] = value;
        return set.apply(this, arguments);
      };
      XMLHttpRequest.prototype.send = function(body) {
        var info = this.__idut, xhr = this;
        if (info) {
          note(info.url, info.headers, body);
          xhr.addEventListener('load', function() {
            try {
              var text = xhr.responseType === 'json' ? JSON.stringify(xhr.response) : xhr.responseText;
              keep(info.url, text);
              report(info, body, text);
            } catch (e) {}
          });
        }
        return send.apply(this, arguments);
      };
      if (window.fetch) {
        var plain = window.fetch.bind(window);
        window.fetch = function(input, init) {
          if (typeof input !== 'string') return plain(input, init);
          var url = fix(input), headers = {};
          try { new Headers((init && init.headers) || {}).forEach(function(value, name) { headers[name] = value; }); } catch (e) {}
          note(url, headers, init && init.body);
          return plain(url, init).then(function(response) {
            response.clone().text().then(function(text) {
              keep(url, text);
              report({url: url, method: init && init.method, headers: headers}, init && init.body, text);
            }).catch(function() {});
            return response;
          });
        };
      }
    })();
    """
}

extension SportsDoor: WKNavigationDelegate {
    /// 学校的入口有时会跳到校内地址，校外打不开，换成 WebVPN 的再走。
    func webView(
        _ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url, navigationAction.targetFrame?.isMainFrame ?? true else { return decisionHandler(.allow) }
        pages.append(url)
        guard SportsPlatform.isDirect(url), route == .tunnel else { return decisionHandler(.allow) }
        // 刚打开 WebVPN 的地址，内容还没出来就被转回同一页的校内地址：在校园网里，WebVPN 不替人转发。
        // 再换回去只会来回转个没完，所以由它去，后面也都直接连。
        if let opening, SportsPlatform.isTunneled(opening), opening.path.hasSuffix(url.path) {
            route = .campus
            mark("在校园网里，直接连体育平台")
            return decisionHandler(.allow)
        }
        decisionHandler(.cancel)
        load(SportsPlatform.tunneled(url.absoluteString))
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation?) { opening = nil }
}

extension SportsDoor: WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        let info = JSON(message.body)
        if let page = info["page"].string.flatMap({ URL(string: $0) }), page != pages.last { pages.append(page) }
        guard let address = info["address"].string, calls.count < 60 else { return }
        calls.append(SportsCall(
            address: SportsPlatform.tunneled(address), method: info["method"].string ?? "GET",
            body: info["body"].string ?? "", reply: info["reply"].string ?? "", hasToken: info["hasToken"].bool ?? false
        ))
    }
}
