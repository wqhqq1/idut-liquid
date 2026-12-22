@_exported import UIKit
func nope() -> Never { fatalError() }
@MainActor public final class WKHTTPCookieStore: NSObject { public func setCookie(_ c: HTTPCookie) async {}; public func allCookies() async -> [HTTPCookie] { nope() } }
@MainActor public final class WKWebsiteDataStore: NSObject { public class func `default`() -> WKWebsiteDataStore { nope() }; public class func nonPersistent() -> WKWebsiteDataStore { nope() }; public var httpCookieStore: WKHTTPCookieStore { nope() } }
public enum WKUserScriptInjectionTime: Int, Sendable { case atDocumentStart, atDocumentEnd }
@MainActor public final class WKUserScript: NSObject { public init(source: String, injectionTime: WKUserScriptInjectionTime, forMainFrameOnly: Bool) {} }
@MainActor public final class WKScriptMessage: NSObject { public var body: Any { nope() }; public var name: String { nope() } }
@MainActor public protocol WKScriptMessageHandler: NSObjectProtocol { func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) }
@MainActor public final class WKUserContentController: NSObject { public func addUserScript(_ s: WKUserScript) {}; public func add(_ h: any WKScriptMessageHandler, name: String) {}; public func removeAllScriptMessageHandlers() {} }
@MainActor public final class WKWebViewConfiguration: NSObject { public nonisolated override init() {}; public var websiteDataStore: WKWebsiteDataStore { get { nope() } set {} }; public var allowsInlineMediaPlayback = true; public var upgradeKnownHostsToHTTPS = true; public var userContentController: WKUserContentController { get { nope() } set {} } }
@MainActor public final class WKFrameInfo: NSObject { public var isMainFrame: Bool { nope() };}
@MainActor public final class WKNavigation: NSObject {}
@MainActor public final class WKWindowFeatures: NSObject {}
@MainActor public final class WKNavigationAction: NSObject { public var request: URLRequest { nope() }; public var targetFrame: WKFrameInfo? { nope() } }
public enum WKNavigationActionPolicy: Int, Sendable { case cancel, allow, download }
@MainActor public protocol WKNavigationDelegate: NSObjectProtocol {
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void)
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation?)
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation?)
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation?, withError error: any Error)
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) }
@MainActor public protocol WKUIDelegate: NSObjectProtocol {
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView?
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor @Sendable () -> Void)
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor @Sendable (Bool) -> Void) }
public final class NSKeyValueObservation: NSObject {}
public struct NSKeyValueObservedChange<V> {}
@MainActor open class WKWebView: UIView {
    public init(frame: CGRect, configuration: WKWebViewConfiguration) { super.init(frame: frame) }
    public var configuration: WKWebViewConfiguration { nope() }; public var customUserAgent: String?; public weak var navigationDelegate: (any WKNavigationDelegate)?; public weak var uiDelegate: (any WKUIDelegate)?
    public var allowsBackForwardNavigationGestures = false; public var isLoading: Bool { nope() }; public var estimatedProgress: Double { nope() }; public var canGoBack: Bool { nope() }; public var canGoForward: Bool { nope() }; public var url: URL? { nope() }
    @discardableResult public func load(_ r: URLRequest) -> WKNavigation? { nope() }; @discardableResult public func reload() -> WKNavigation? { nope() }; @discardableResult public func goBack() -> WKNavigation? { nope() }; @discardableResult public func goForward() -> WKNavigation? { nope() }; public func stopLoading() {}
    public func evaluateJavaScript(_ s: String, completionHandler: (@MainActor @Sendable (Any?, (any Error)?) -> Void)? = nil) {} 
    public nonisolated func observe<V>(_ k: KeyPath<WKWebView, V>, changeHandler: @escaping @Sendable (WKWebView, NSKeyValueObservedChange<V>) -> Void) -> NSKeyValueObservation { nope() } }
