import Foundation
import WebKit

/// 应用里所有网页共用的浏览环境。只在内存里，登录 Cookie 不会写到磁盘。
@MainActor
enum WebSession {
    private(set) static var store = WKWebsiteDataStore.nonPersistent()

    static func reset() { store = WKWebsiteDataStore.nonPersistent() }

    /// 打开网页前，把原生这边的登录状态交给网页。
    static func push(_ cookies: [StoredCookie]) async {
        for cookie in cookies.compactMap(\.httpCookie) {
            await store.httpCookieStore.setCookie(cookie)
        }
    }

    static func pull() async -> [StoredCookie] {
        await store.httpCookieStore.allCookies().map(StoredCookie.init)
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
