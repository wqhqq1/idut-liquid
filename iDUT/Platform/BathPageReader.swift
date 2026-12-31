import UIKit
import WebKit

/// 校方未给出可直接识别的空位数字时，像考试安排一样，只读取页面生成的列表。
/// 一次只读一个区域，读完立即销毁网页。整个可见界面、筛选和选中状态都由 SwiftUI 管理。
@MainActor
enum BathPageReader {
    static func read(pass: CardPass, areaID: String?, room: String, campus: String?) async throws -> BathReport {
        guard let url = pass.bathURL else { throw SchoolError.unavailable("无法打开浴室查询") }
        let web = WKWebView.offscreen(agent: .campus)
        UIApplication.shared.activeWindow?.addSubview(web)
        defer {
            web.stopLoading()
            web.removeFromSuperview()
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.setValue("https://card.m.dlut.edu.cn/homerj/openHomePage", forHTTPHeaderField: "Referer")
        web.load(request)
        var requested: BathArea?
        for _ in 0..<50 {
            try await Task.sleep(for: .milliseconds(300))
            guard let current = web.url, !web.isLoading else { continue }
            if LoginPage.matches(current) { throw SchoolError.needLogin("玉兰卡登录已过期，请重新登录") }
            guard current.host == url.host, current.scheme == "https", current.path == url.path,
                  let text = await web.text(from: snapshot), let root = JSON(text: text) else { continue }
            if root["login"].bool == true { throw SchoolError.needLogin("玉兰卡登录已过期，请重新登录") }
            guard let areas = BathParser.areas(JSON(["data": root["areas"].raw ?? []])),
                  let active = root["active"].string else { continue }
            let area = try BathParser.choose(areas, id: areaID, room: room, campus: campus)
            if active != area.id {
                if requested == nil, root["ready"].bool == true, let index = areas.firstIndex(of: area) {
                    requested = area
                    // 只把从当前页面取到的整数下标交回校方的区域切换控件。
                    _ = await web.text(from: "(\(switchArea))(\(index))")
                }
                continue
            }
            guard root["ready"].bool == true else { continue }
            let halls = (root["rows"].array ?? []).compactMap { row -> BathHall? in
                guard let name = row["name"].string else { return nil }
                return BathParser.hall(name: name, section: row["section"].string, status: row["status"].string,
                                       metrics: row["metrics"].array?.compactMap(\.string) ?? [], detail: row["detail"].string ?? "")
            }
            guard !halls.isEmpty || root["empty"].bool == true else { continue }
            return BathReport(areas: areas, area: area, halls: halls, readAt: AppClock.now)
        }
        throw SchoolError.unavailable("暂时读不到浴室空位，请重试或打开网页版")
    }

    // 切区后旧卡片会短暂停留，必须等列表真正换过，不能把上一区的数据算到新的区域。
    private static let switchArea = #"""
    function(index) {
        const bar = document.querySelector('.month-w');
        const tab = bar && bar.querySelectorAll('.swiper-slide:not(.swiper-slide-duplicate)')[index];
        const list = document.querySelector('#br-view');
        if (!list || !tab || !tab.querySelector('.areacode_input')) return;
        window.__idutBathOld = { first: list.querySelector('.br-view'), text: list.innerText };
        if (bar.swiper && bar.swiper.slideTo) bar.swiper.slideTo(index, 200, true);
        else tab.click();
    }
    """#

    private static let snapshot = #"""
    (() => {
        if (location.origin !== 'https://card.m.dlut.edu.cn' || location.pathname !== '/waterpage/openMBathroomDevice') return;
        const clean = el => (el?.innerText || '').replace(/\s+/g, ' ').trim();
        const tabs = [...document.querySelectorAll('.month-w .swiper-slide:not(.swiper-slide-duplicate)')];
        const code = tab => tab?.querySelector('.areacode_input')?.value;
        const areas = tabs.map(tab => ({areacode: code(tab), areaname: clean(tab.querySelector('p'))}));
        const active = code(tabs.find(t => t.classList.contains('swiper-slide-active'))) || code(tabs[0]);
        const list = document.querySelector('#br-view');
        if (!list || !tabs.length) {
            if (/登录已过期|请重新登录|openid无效|请先登录/i.test(clean(document.body))) return '{"login":true}';
            return;
        }
        const old = window.__idutBathOld;
        if (old && old.first === list.querySelector('.br-view') && old.text === list.innerText) return;
        if (window.jQuery && jQuery.active > 0) return;
        const rows = [];
        for (const card of list.querySelectorAll('.br-view')) {
            const name = clean(card.querySelector('.br-title span')) || clean(card.querySelector('.br-title'));
            const status = clean(card.querySelector('.br-status'));
            const panels = [...card.querySelectorAll('.br-middle')];
            for (const panel of panels.length ? panels : [card]) {
                const section = /bgboy/.test(panel.className) ? '男浴' : /bggirl/.test(panel.className) ? '女浴' : '';
                const metrics = [...panel.querySelectorAll('div,li,span,p')].map(clean)
                    .filter(s => s.length <= 48 && (s.match(/\d+/g) || []).length === 1 && /[\u4e00-\u9fff]/.test(s));
                for (const [selector, label] of [['.br-mid-sum', '全部'], ['.br-mid-free,.br-mid-idle', '空闲']]) {
                    const value = clean(panel.querySelector(selector));
                    if (/^\d{1,5}$/.test(value)) metrics.push(label + ' ' + value);
                }
                rows.push({name, section, status, metrics, detail: clean(panel).slice(0, 180)});
            }
        }
        const empty = !rows.length && /暂无|没有.*(?:浴室|数据)|无数据/.test(clean(list));
        return JSON.stringify({areas, active, rows, empty, ready: empty || rows.length > 0});
    })()
    """#
}
