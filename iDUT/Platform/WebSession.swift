import Foundation
import WebKit

/// 应用里所有网页共用的浏览环境。只在内存里，登录 Cookie 不会写到磁盘。
@MainActor
enum WebSession {
    private(set) static var store = WKWebsiteDataStore.nonPersistent()
    private static var visit = WebVisit()

    static func reset() {
        store = .nonPersistent()
        visit = WebVisit()
    }

    /// 登录换过，或者放太久了，就该从头登录一遍。
    static func isStale(for login: SchoolSession.Stamp?) -> Bool { visit.isStale(for: login, at: .now) }

    /// 打开网页前，把原生这边的登录状态交给网页。
    static func push(_ cookies: [StoredCookie], for login: SchoolSession.Stamp?) async {
        visit.use(login, at: .now)
        await fill(store, with: cookies)
    }

    /// 已经打开的网页登录过期了，把它的登录状态整个换掉。
    static func refill(_ web: WKWebView, with cookies: [StoredCookie], for login: SchoolSession.Stamp?) async {
        let store = web.configuration.websiteDataStore
        await store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
        await fill(store, with: cookies)
        if store === self.store { visit.use(login, at: .now) }
    }

    private static func fill(_ store: WKWebsiteDataStore, with cookies: [StoredCookie]) async {
        for cookie in cookies.compactMap(\.httpCookie) { await store.httpCookieStore.setCookie(cookie) }
    }

    /// 取回网页里的登录状态。`web` 为空时取最近打开的那个环境。
    static func pull(from web: WKWebView? = nil) async -> [StoredCookie] {
        visit.leave(at: .now)
        return await (web?.configuration.websiteDataStore ?? store).httpCookieStore.allCookies().map(StoredCookie.init)
    }

    static func configuration() -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = store
        configuration.allowsInlineMediaPlayback = true
        // 教务系统只有 http，不能自动升级成 https。
        configuration.upgradeKnownHostsToHTTPS = false
        return configuration
    }
}
