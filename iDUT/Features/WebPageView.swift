import SwiftUI
import UIKit
import WebKit

/// 学校网页。按钮都放在顶部的液态玻璃工具栏里，底部留给网页自己，免得挡住它的按钮。
struct WebPageView: View {
    var route: WebRoute
    /// 网页组件很重，等页面真正出现时再建，而且只建一次。
    @State private var page: WebPageController?

    var body: some View {
        ZStack {
            Palette.page.ignoresSafeArea()
            if let page { WebPageBody(route: route, page: page) }
        }
        .onAppear { if page == nil { page = WebPageController(route: route, recorder: route.recorder) } }
    }
}

private struct WebPageBody: View {
    var route: WebRoute
    var page: WebPageController
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var reviewsTrace = false

    var body: some View {
        NavigationStack {
            WebContent(page: page)
                .ignoresSafeArea(edges: .bottom)
                .overlay {
                    if let problem = page.problem {
                        ContentUnavailableView {
                            Label("网页没打开", systemImage: "wifi.exclamationmark")
                        } description: {
                            Text(problem)
                        } actions: {
                            Button("重新加载") { page.reload() }.buttonStyle(.glassProminent).tint(Palette.action)
                        }
                        .background(Palette.page)
                    } else if !page.hasContent {
                        ProgressView("正在登录学校网页")
                    }
                }
                .overlay(alignment: .top) {
                    if page.isLoading && page.hasContent {
                        ProgressView(value: page.progress).progressViewStyle(.linear).accessibilityLabel("网页加载进度")
                    }
                }
                .navigationTitle(route.title)
                .softTopEdge()
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("关闭", systemImage: "xmark") { dismiss() }
                    }
                    if route.recorder != nil {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("结束记录") { reviewsTrace = true }.buttonStyle(.glassProminent).tint(Palette.action)
                        }
                    }
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button("后退", systemImage: "chevron.left") { page.goBack() }.disabled(!page.canGoBack)
                        Menu("更多", systemImage: "ellipsis") {
                            Button("刷新", systemImage: "arrow.clockwise") { page.reload() }
                            Button("前进", systemImage: "chevron.right") { page.goForward() }.disabled(!page.canGoForward)
                            Divider()
                            Button(page.agent == .desktop ? "切换到手机版" : "切换到桌面版", systemImage: "rectangle.on.rectangle") {
                                page.switchAgent()
                            }
                            if let url = page.url {
                                Button("在浏览器打开", systemImage: "safari") { UIApplication.shared.open(url) }
                            }
                        }
                    }
                }
        }
        .sheet(isPresented: $reviewsTrace) { TraceReview() }
        .task {
            page.start(await model.address(for: route))
        }
        .overlay(alignment: .top) { NoticeBanner() }
        .onDisappear {
            page.close()
            Task { await model.finishWeb() }
        }
        .onChange(of: page.notice) { _, notice in
            if let notice { model.notice = notice; page.notice = nil }
        }
    }
}

private struct WebContent: UIViewRepresentable {
    var page: WebPageController

    func makeUIView(context: Context) -> WKWebView {
        page.web.scrollView.topEdgeEffect.style = .soft
        return page.web
    }

    func updateUIView(_ view: WKWebView, context: Context) {}
}
