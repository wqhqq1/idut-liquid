import SwiftUI
import UIKit
import WebKit

/// 录制学校网页的工作过程：点了什么、请求了哪些地址、页面怎么变。
/// 内容先抹掉个人信息再存到本机，只有用户自己点分享才会离开这台设备。
@MainActor
final class PageRecorder: NSObject {
    private var trace: PageTrace
    private let started = Date()
    private var saved = 0
    private var seen: Set<String> = []
    private let envelope = CardEnvelope(cipher: CardCipher())
    /// 只记跳转和请求的大概，用来看登录卡在哪一步，可以跨好几个网页一直记。
    let isBrief: Bool
    private let bathOnly: Bool
    private var isStopped = false

    /// `continues` 是接着上次的写，应用重新打开过也不会断。
    init(secrets: [String], isBrief: Bool = false, continues: Bool = false, bathOnly: Bool = false) {
        self.isBrief = isBrief
        self.bathOnly = bathOnly
        let used = continues ? (try? FileManager.default.attributesOfItem(atPath: Self.file.path)[.size] as? Int) ?? 0 : 0
        trace = PageTrace(secrets: secrets, limit: isBrief ? 600_000 : 1_200_000, used: used)
        super.init()
        if !continues { Self.discard() }
        if bathOnly {
            trace.add("浴室查询", at: 0, "只记录浴室查询字段和列表样例。切换区域后请结束记录。")
            save()
        } else {
            note(used > 0 ? "应用重新打开了" : "环境", Self.environment)
        }
    }

    func hide(_ secrets: [String]) { trace.hide(secrets) }

    func stop() { isStopped = true }

    func attach(to configuration: WKWebViewConfiguration) {
        configuration.userContentController.removeScriptMessageHandler(forName: "idutTrace")
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.script(bathOnly: bathOnly), injectionTime: .atDocumentStart, forMainFrameOnly: bathOnly)
        )
        configuration.userContentController.add(self, name: "idutTrace")
    }

    func note(_ kind: String, _ text: String, isCode: Bool = false) {
        guard !isStopped, !bathOnly else { return }
        var text = text
        if isBrief {
            guard let short = Self.brief(kind, text) else { return }
            text = short
        }
        if kind.hasSuffix("程序") || kind == "页面内容" {
            // 同一个程序和同一张页面只记一次，记录才装得下关键的部分。
            let mark = kind == "外部程序" ? String(text.prefix { $0 != "\n" }) : text
            guard seen.insert(kind + mark).inserted else { return }
        } else if let start = text.range(of: "{\"datajson\""), let plain = envelope.openBody(String(text[start.lowerBound...])) {
            text = text[..<start.lowerBound] + "（解开后）" + plain
        }
        trace.add(kind, at: Date().timeIntervalSince(started), text, isCode: isCode)
        save()
    }

    private static func brief(_ kind: String, _ text: String) -> String? {
        // WebVPN 地址里那一长串是加密过的主机名，换成看得懂的。
        let text = text.replacingOccurrences(of: SportsPlatform.tunnel, with: SportsPlatform.gateway + "/体育平台")
            .replacingOccurrences(of: SchoolLinks.campusMap, with: SportsPlatform.gateway + "/校园地图")
        switch kind {
        case "外部程序": return nil
        case "页内程序": return text.contains("location") ? String(text.prefix(1500)) : nil
        case "页面内容": return String(text.prefix(2500))
        case "请求", "回应", "提交表单":
            // 玉兰卡的内容和登录无关，加密过的也不留。
            let plain = text.range(of: "{\"datajson\"").map { text[..<$0.lowerBound] + "（没有记内容）" } ?? text[...]
            return String(plain.prefix(1000))
        default: return text
        }
    }

    /// 每多一条就写一次，应用中途退出也不会丢。
    private func save() {
        let fresh = trace.lines[saved...].map { $0 + "\n\n" }.joined()
        saved = trace.lines.count
        guard !fresh.isEmpty else { return }
        let data = Data(fresh.utf8)
        if let handle = try? FileHandle(forWritingTo: Self.file) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: Self.file)
        }
    }

    static let file = FileManager.default.temporaryDirectory.appendingPathComponent("网页记录.txt")

    static var lastText: String? { try? String(contentsOf: file, encoding: .utf8) }

    static func discard() { try? FileManager.default.removeItem(at: file) }

    /// 签名带了哪些权限，决定小组件能不能和应用共享数据。只记权限的名字，不记团队和证书。
    private static var environment: String {
        var lines = ["系统 \(UIDevice.current.systemVersion)，\(UIDevice.current.model)"]
        let bundle = Bundle.main
        lines.append("版本 \(bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") ?? "?")，包名后缀有改动：\(bundle.bundleIdentifier != "local.idut.liquid")")
        if let url = bundle.url(forResource: "embedded", withExtension: "mobileprovision"), let data = try? Data(contentsOf: url),
           let start = data.range(of: Data("<plist".utf8)), let end = data.range(of: Data("</plist>".utf8)),
           let plist = try? PropertyListSerialization.propertyList(from: data[start.lowerBound..<end.upperBound], format: nil) as? [String: Any] {
            let rights = plist["Entitlements"] as? [String: Any] ?? [:]
            lines.append("签名权限：\(rights.keys.sorted().joined(separator: "、"))")
            lines.append("共享容器：\((rights["com.apple.security.application-groups"] as? [String])?.count ?? 0) 个")
            if let created = plist["CreationDate"] as? Date, let expires = plist["ExpirationDate"] as? Date {
                lines.append("签名有效 \(Int(expires.timeIntervalSince(created) / 86_400)) 天")
            }
        } else {
            lines.append("没有描述文件")
        }
        return lines.joined(separator: "\n")
    }

    /// 只在学校的页面里工作，不改动网页的行为。
    private static func script(bathOnly: Bool) -> String {
        """
    (function() {
      if (window.__idutTrace || !/(^|\\.)dlut\\.edu\\.cn$/.test(location.hostname)) return;
      var bathOnly = \(bathOnly ? "true" : "false");
      if (bathOnly && (location.origin !== 'https://card.m.dlut.edu.cn' || location.pathname !== '/waterpage/openMBathroomDevice')) return;
      const queries = \(JSON.encode(BathTrace.queries.sorted()) ?? "[]");
      function allowed(url) {
        if (!bathOnly) return true;
        try {
          const target = new URL(url, location.href);
          return target.origin === location.origin && queries.includes(target.pathname);
        } catch (e) { return false; }
      }
      window.__idutTrace = true;
      var plainFetch = window.fetch ? window.fetch.bind(window) : null;
      function send(kind, text, code) {
        if (bathOnly && !['请求','回应','浴室列表'].includes(kind)) return;
        try { window.webkit.messageHandlers.idutTrace.postMessage({kind: kind, text: String(text), code: !!code}); } catch (e) {}
      }
      function cut(text, n) { text = text == null ? '' : String(text); return text.length > n ? text.slice(0, n) + '…（共' + text.length + '字）' : text; }
      function body(data) {
        try {
          if (data == null) return '';
          if (typeof data === 'string') return data;
          if (data instanceof URLSearchParams) return data.toString();
          if (data instanceof FormData) { var parts = []; data.forEach(function(v, k) { parts.push(k + '=' + (typeof v === 'string' ? v : '文件')); }); return parts.join('&'); }
          return '（' + Object.prototype.toString.call(data) + '）';
        } catch (e) { return '（读不出）'; }
      }
      var open = XMLHttpRequest.prototype.open, push = XMLHttpRequest.prototype.send;
      XMLHttpRequest.prototype.open = function(method, url) { this.__idut = {method: method, url: url}; return open.apply(this, arguments); };
      XMLHttpRequest.prototype.send = function(data) {
        var info = this.__idut || {}, xhr = this;
        if (!allowed(info.url)) return push.apply(this, arguments);
        const target = new URL(info.url, location.href);
        send('请求', info.method + ' ' + (bathOnly ? target.pathname : target.href) + '\\n内容：' + cut(body(data), bathOnly ? 64000 : 4000));
        xhr.addEventListener('loadend', function() {
          var text = '';
          try { text = xhr.responseType === '' || xhr.responseType === 'text' ? xhr.responseText : xhr.responseType === 'json' ? JSON.stringify(xhr.response) : '（' + xhr.responseType + '）'; } catch (e) {}
          send('回应', xhr.status + ' ' + (bathOnly ? target.pathname : info.url) + '\\n' + cut(text, bathOnly ? 600000 : 200000));
          later();
        });
        return push.apply(this, arguments);
      };
      if (plainFetch) window.fetch = function(input, init) {
        var url = typeof input === 'string' ? input : (input && input.url) || String(input);
        if (!allowed(url)) return plainFetch(input, init);
        var method = (init && init.method) || (input && input.method) || 'GET';
        const target = new URL(url, location.href);
        const requestBody = text => send('请求', method + ' ' + (bathOnly ? target.pathname : target.href) + '\\n内容：' + cut(text, bathOnly ? 64000 : 4000));
        if (bathOnly && !init?.body && input instanceof Request) {
          try { input.clone().text().then(requestBody).catch(() => {}); } catch (e) {}
        } else { requestBody(body(init && init.body)); }
        return plainFetch(input, init).then(function(response) {
          try { response.clone().text().then(function(text) { send('回应', response.status + ' ' + (bathOnly ? target.pathname : url) + '\\n' + cut(text, bathOnly ? 600000 : 16000)); later(); }); } catch (e) {}
          return response;
        });
      };
      document.addEventListener('click', function(event) {
        if (bathOnly) { later(); return; }
        var node = event.target;
        for (var i = 0; node && node !== document && i < 5; i++) {
          if (/^(A|BUTTON|INPUT|LI|LABEL)$/.test(node.tagName) || node.onclick || node.getAttribute('onclick') || node.getAttribute('data-url')) break;
          node = node.parentNode;
        }
        if (!node || node === document) node = event.target;
        send('点击', '“' + cut((node.innerText || node.value || '').trim(), 60) + '”\\n' + cut(node.outerHTML, 900));
        later();
      }, true);
      function form(target) {
        if (bathOnly) return;
        var parts = [];
        for (var i = 0; i < target.elements.length; i++) { var e = target.elements[i]; if (e.name) parts.push(e.name + '=' + (e.type === 'password' ? '' : e.value)); }
        send('提交表单', (target.method || 'get') + ' ' + target.action + '\\n内容：' + cut(parts.join('&'), 4000));
      }
      document.addEventListener('submit', function(event) { form(event.target); }, true);
      var submit = HTMLFormElement.prototype.submit;
      HTMLFormElement.prototype.submit = function() { try { form(this); } catch (e) {} return submit.apply(this, arguments); };

      var last = '', count = 0, timer = null, read = {};
      function later() { if (!timer) timer = setTimeout(function() { timer = null; snapshot(); }, 900); }
      function snapshot() {
        if (!document.body || count > 14) return;
        if (bathOnly) {
          const cards = [...document.querySelectorAll('#br-view .br-view')].slice(0, 2);
          if (!cards.length) return;
          const rows = cards.map(card => [...card.querySelectorAll('[class*="br-"]')].map(el => {
            const style = [...el.classList].filter(s => /^br-[a-z-]+$/i.test(s)).join(' ');
            const value = (el.innerText || '').trim().replace(/\\s+/g, ' ');
            return style + (value && value.length <= 44 && !el.closest('.br-title,.br-top') ? ' ' + value : '');
          }).join('\\n')).join('\\n');
          if (last !== rows) { last = rows; count++; send('浴室列表', rows); }
          return;
        }
        var copy = document.body.cloneNode(true);
        copy.querySelectorAll('script, style, svg').forEach(function(n) { n.remove(); });
        var html = copy.outerHTML.replace(/\\s+/g, ' ');
        // 倒计时每秒都在变，只看数字以外的变化。
        var shape = html.replace(/\\d+/g, '0');
        if (shape === last) return;
        last = shape; count += 1;
        send('页面内容', location.href + '\\n标题：' + document.title + '\\n' + cut(html, 60000));
        scripts();
      }
      function scripts() {
        document.querySelectorAll('script').forEach(function(node) {
          var id = node.src || node.textContent;
          if (!id || read[id]) return;
          read[id] = true;
          if (!node.src) { send('页内程序', cut(node.textContent.trim(), 60000), true); return; }
          var name = node.src.split('?')[0];
          if (new URL(node.src).hostname !== location.hostname || /jquery|vue|zepto|swiper|weui|layer|mui|echarts|bootstrap|vconsole|moment|qrcode|jsencrypt|crypto|encryption|dkyw|whistle|weixin|\\/wp-|wxhide|i18n|mhdialog|pinyin|select2|\\.min\\.js/i.test(name)) { send('外部程序', name); return; }
          if (!plainFetch) { send('外部程序', name); return; }
          plainFetch(node.src).then(function(r) { return r.text(); }).then(function(text) { send('外部程序', name + '\\n' + cut(text, 60000), true); }).catch(function() { send('外部程序', name + '（读取失败）'); });
        });
      }
      function watch() {
        later();
        new MutationObserver(later).observe(document.documentElement, {childList: true, subtree: true, characterData: true});
      }
      if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', watch); else watch();
      window.addEventListener('pagehide', snapshot);
    })();
    """
    }
}

extension PageRecorder: WKScriptMessageHandler {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let kind = body["kind"] as? String, let text = body["text"] as? String else { return }
        if bathOnly {
            guard !isStopped, message.frameInfo.isMainFrame, message.frameInfo.securityOrigin.host == "card.m.dlut.edu.cn",
                  message.frameInfo.securityOrigin.protocol == "https" else { return }
            if kind == "浴室列表" {
                trace.add(kind, at: Date().timeIntervalSince(started), BathTrace.list(text))
            } else if ["请求", "回应"].contains(kind), let packet = BathTrace.packet(text, envelope: envelope) {
                trace.add(kind, at: Date().timeIntervalSince(started), packet)
            }
            save()
            return
        }
        note(kind, text, isCode: body["code"] as? Bool ?? false)
    }
}

/// 录完以后给用户看的页面：先过目，再决定要不要发。
struct TraceReview: View {
    @State private var text = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(text)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
            }
            .safeAreaBar(edge: .top, spacing: 0) {
                Text("姓名、学号、登录凭据、余额和数字码已隐去，分享前请确认内容。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
            }
            .navigationTitle("网页记录")
            .softTopEdge()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("关闭", systemImage: "xmark") { dismiss() } }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("删除", systemImage: "trash", role: .destructive) { PageRecorder.discard(); dismiss() }
                    ShareLink(item: PageRecorder.file) { Label("分享", systemImage: "square.and.arrow.up") }
                }
            }
        }
        .task { text = PageRecorder.lastText ?? "没有记录" }
    }
}
