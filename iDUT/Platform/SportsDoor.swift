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

    init(mark: @escaping (String) -> Void) {
        self.mark = mark
        web = .offscreen(agent: .campus, script: Self.script)
        super.init()
        web.navigationDelegate = self
    }

    /// `entry` 是学校服务列表里通往体育平台的地址，带着当前令牌。
    func read(entry: String?, userID: String, now: Date) async throws -> (count: SportsCount, pass: SportsPass) {
        UIApplication.shared.activeWindow?.addSubview(web)
        defer {
            web.stopLoading()
            web.navigationDelegate = nil
            web.removeFromSuperview()
        }
        do {
            try await passGateway()
            mark("过了 WebVPN")
            load(entry.map(SportsPlatform.tunneled) ?? SportsPlatform.runPage)
            try await reachPlatform()
            mark(entry == nil ? "没找到学校的入口，直接进了平台" : "从学校的入口进了平台")
            let seen = try await waitForRequest()
            mark("平台给出了数据")
            return try await count(seen, userID: userID, now: now)
        } catch {
            mark("停在 " + SportsAttempt.place(web.url))
            throw error
        }
    }

    private func load(_ address: String) {
        guard let url = URL(string: address) else { return }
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

    private func reachPlatform() async throws {
        for attempt in 0..<50 {
            try await Task.sleep(for: .milliseconds(500))
            if web.url?.path.contains("/mobilenew") == true || web.url?.path.contains("/mobile/") == true { return }
            // 学校给的入口没把人带到时，直接去长跑页面。
            if attempt == 24 { load(SportsPlatform.runPage) }
        }
        throw SchoolError.unavailable("体育平台一直没打开，请稍后重试")
    }

    /// 平台首页不会读长跑数据，要转到长跑页面才会带着凭据发请求。
    private func waitForRequest() async throws -> JSON {
        var loginSightings = 0
        for attempt in 0..<30 {
            try await Task.sleep(for: .milliseconds(700))
            let seen = await web.text(from: "JSON.stringify(window.__idutSports || {})").flatMap { JSON(text: $0) }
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
        var bases = [seen["base"].string, SportsPlatform.tunnel + "/mobile/", SportsPlatform.tunnel + "/", SportsPlatform.tunnel + "/mobilenew/"].compactMap { $0 }
        bases = bases.enumerated().filter { bases.firstIndex(of: $0.element) == $0.offset }.map(\.element)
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
        return SportsPass(base: base, headers: headers, userID: userID, cookie: URL(string: base).flatMap { jar.header(for: $0) } ?? "")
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
      var open = XMLHttpRequest.prototype.open, set = XMLHttpRequest.prototype.setRequestHeader, send = XMLHttpRequest.prototype.send;
      XMLHttpRequest.prototype.open = function(method, url) {
        var parts = Array.prototype.slice.call(arguments);
        parts[1] = fix(url);
        this.__idut = {url: parts[1], headers: {}};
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
          xhr.addEventListener('load', function() { try { keep(info.url, xhr.responseType === 'json' ? JSON.stringify(xhr.response) : xhr.responseText); } catch (e) {} });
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
            response.clone().text().then(function(text) { keep(url, text); }).catch(function() {});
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
        guard let url = navigationAction.request.url, navigationAction.targetFrame?.isMainFrame ?? true, SportsPlatform.isDirect(url) else {
            return decisionHandler(.allow)
        }
        decisionHandler(.cancel)
        load(SportsPlatform.tunneled(url.absoluteString))
    }
}
