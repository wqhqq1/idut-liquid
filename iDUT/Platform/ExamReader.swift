import UIKit
import WebKit

/// 考试安排由教务网页用脚本生成，没有单独的接口。
/// 这里在屏幕外打开那个页面，等它加载完再把考试数据取出来。
/// 做法和脚本移植自 my-dut（GPL-3.0）的 data/AcademicReader.kt。
@MainActor
final class ExamReader {
    private let web: WKWebView

    init() { web = .offscreen(agent: .desktop) }

    func read(now: Date) async throws -> ExamBoard {
        // 不在窗口里的网页会被系统降速，所以先挂到窗口上。
        UIApplication.shared.activeWindow?.addSubview(web)
        defer {
            web.stopLoading()
            web.removeFromSuperview()
        }

        var address = SchoolLinks.examArrange
        var jumped = false
        load(address)
        var loginSightings = 0
        for attempt in 0..<50 {
            try await Task.sleep(for: .milliseconds(attempt == 0 ? 650 : 700))
            let result = await web.text(from: Self.script)
            switch ExamParser.state(from: result, now: now) {
            case .ready(let board):
                return board
            case .needLogin:
                // 统一认证要跳好几次，刚看到登录页时先等等。
                loginSightings += 1
                if loginSightings >= 6 { throw SchoolError.needLogin("教务系统的登录状态失效了，请重新登录") }
            case .waiting(let next):
                if let next, !jumped, attempt >= 3, next != address {
                    jumped = true
                    address = next
                    load(next)
                }
            }
        }
        throw SchoolError.unavailable("考试安排一直没加载出来，请稍后重试或打开网页版")
    }

    private func load(_ address: String) {
        guard let url = URL(string: address) else { return }
        web.load(URLRequest(url: url))
    }

    private static let script = #"""
    (function() {
      function clean(s) { return (s || '').replace(/\s+/g, ' ').trim(); }
      function needLogin() {
        if ((location.href || '').indexOf('sso.dlut.edu.cn') >= 0) return true;
        var text = (document.title || '') + '\n' + (document.body ? document.body.innerText : '');
        return /统一身份认证|登入页面|用户登录|账号登录/.test(text.slice(0, 1200));
      }
      function semester() {
        var select = document.querySelector('select#semester, select[name="semester"], select[name="semesterId"]');
        if (!select || !select.options.length || select.selectedIndex < 0) return {name: '', id: ''};
        return {name: clean(select.options[select.selectedIndex].text), id: select.value || ''};
      }
      function tableData(table) {
        var rows = Array.prototype.slice.call(table.querySelectorAll('tr'));
        var head = table.querySelector('thead tr:last-child') || rows[0];
        var headers = head ? Array.prototype.slice.call(head.cells).map(function(c) { return clean(c.innerText); }) : [];
        var body = table.querySelectorAll('tbody tr');
        var list = body.length ? Array.prototype.slice.call(body) : rows.slice(1);
        return {
          headers: headers,
          rows: list.filter(function(tr) { return tr !== head && tr.cells.length && tr.innerText.indexOf('暂无') < 0; })
            .map(function(tr) { return Array.prototype.slice.call(tr.cells).map(function(td) { return clean(td.innerText); }); })
        };
      }
      function nextUrl() {
        var link = document.querySelector('a[href*="/exam-arrange/info/"]');
        if (link && link.href) return link.href;
        var match = (document.documentElement ? document.documentElement.innerHTML : '')
          .match(/studentId['"]?\s*[:=]\s*['"]?([0-9]+)/);
        if (!match || location.hostname !== 'jxgl.dlut.edu.cn') return '';
        var id = semester().id;
        return location.origin + '/student/for-std/exam-arrange/info/' + match[1]
          + (id ? '?semesterId=' + encodeURIComponent(id) : '');
      }
      try {
        var term = semester();
        if (Array.isArray(window.studentExamInfoVms)) {
          return JSON.stringify({ready: true, selectedSemester: term.name, exams: window.studentExamInfoVms.map(function(r) {
            var course = r.course || {}, place = r.examPlace || {}, campus = r.requiredCampus || {}, type = r.examType || {};
            return {
              courseName: course.nameZh || course.name || r.courseName || '',
              examTime: r.examTime || r.examTimeStr || '',
              place: place.arrangedExamPlace || [campus.nameZh, r.room].filter(Boolean).join(' '),
              seat: r.alphabetSeatNo || r.seatNo || '',
              type: type.nameZh || '',
              status: r.examStatusStr || (r.examStatus && (r.examStatus['$name'] || r.examStatus.nameZh)) || '',
              remark: r.remark || ''
            };
          })});
        }
        var tables = Array.prototype.slice.call(document.querySelectorAll('table')).filter(function(t) {
          return /考试|考场/.test(t.innerText || '') && t.querySelectorAll('tr').length > 1;
        });
        if (tables.length) {
          return JSON.stringify({ready: true, selectedSemester: term.name, tables: tables.slice(0, 2).map(tableData)});
        }
        if (/暂无考试|暂无数据|没有考试/.test(document.body ? document.body.innerText : '')) {
          return JSON.stringify({ready: true, selectedSemester: term.name, exams: []});
        }
        if (needLogin()) return JSON.stringify({ready: false, needLogin: true});
        return JSON.stringify({ready: false, nextUrl: nextUrl()});
      } catch (e) {
        return JSON.stringify({ready: false});
      }
    })();
    """#
}

extension WKWebView {
    /// 看不见的网页，用来替用户走完只有网页能走的步骤。
    static func offscreen(agent: WebAgent, script: String? = nil) -> WKWebView {
        let configuration = WebSession.configuration()
        if let script {
            configuration.userContentController.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        }
        let web = WKWebView(frame: CGRect(x: -10_000, y: 0, width: 390, height: 800), configuration: configuration)
        web.customUserAgent = agent.userAgent
        web.alpha = 0.01
        web.isUserInteractionEnabled = false
        web.accessibilityElementsHidden = true
        return web
    }

    /// 运行脚本并取回文本。页面正在跳转或脚本没有返回文本时得到 nil。
    func text(from script: String) async -> String? {
        await withCheckedContinuation { continuation in
            evaluateJavaScript(script) { result, _ in continuation.resume(returning: result as? String) }
        }
    }
}

extension UIApplication {
    var activeWindow: UIWindow? {
        let scenes = connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first?.windows.first
    }

    /// 最上层的页面，用来显示网页弹出的提示框。
    var topController: UIViewController? {
        var controller = activeWindow?.rootViewController
        while let next = controller?.presentedViewController { controller = next }
        return controller
    }
}
