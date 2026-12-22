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

enum WebAgent: Sendable {
    /// 学校 App 的网页容器。玉兰卡等页面会检查这个标记，没有就不让进。
    case campus
    case desktop

    static let containerVersion = "3.3.12"

    var userAgent: String {
        switch self {
        case .campus:
            "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 "
                + "(KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1 weishao(3.3.12.75026)"
        case .desktop:
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
                + "(KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36"
        }
    }
}
