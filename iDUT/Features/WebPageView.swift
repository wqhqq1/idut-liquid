import SwiftUI
import UIKit
import WebKit

/// 学校网页。按钮都放在顶部的液态玻璃工具栏里，底部留给网页自己，免得挡住它的按钮。
struct WebPageView: View {
    var route: WebRoute
    var isSingle: Bool
    var close: () -> Void
    @Environment(AppModel.self) private var model
    /// 登录状态准备好以后才建，而且只建一次：它用的是建的那一刻的浏览环境。
    @State private var page: WebPageController?

    var body: some View {
        ZStack {
            Palette.page.ignoresSafeArea()
            WebPageBody(route: route, page: page, isSingle: isSingle, close: close)
        }
        .task {
            guard page == nil else { return }
            let address = await model.address(for: route)
            guard !Task.isCancelled else { return }
            let recorder = await model.recording(for: route, at: address)
            guard !Task.isCancelled else { return }
            let page = WebPageController(route: route, recorder: recorder)
            page.renewLogin = { [model, route] web, byPassword in await model.renewLogin(of: web, for: route, byPassword: byPassword) }
            self.page = page
            page.start(address)
        }
    }
}

private struct WebPageBody: View {
    var route: WebRoute
    var page: WebPageController?
    @Environment(AppModel.self) private var model
    var isSingle: Bool
    var close: () -> Void
    @State private var reviewsTrace = false

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.page.ignoresSafeArea()
                if let page { WebContent(page: page) }
            }
                .ignoresSafeArea(edges: .bottom)
                .overlay {
                    if page?.isRenewing == true {
                        ProgressView("登录已过期，正在重新登录")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Palette.page)
                    } else if let page, let problem = page.problem {
                        ContentUnavailableView {
                            Label("网页加载失败", systemImage: "wifi.exclamationmark")
                        } description: {
                            Text(problem)
                        } actions: {
                            Button("重新加载") { page.reload() }.buttonStyle(.glassProminent).tint(Palette.action)
                        }
                        .background(Palette.page)
                    } else if page?.hasContent != true {
                        ProgressView("正在登录学校网页")
                    }
                }
                .overlay(alignment: .top) {
                    if let page, page.isLoading && page.hasContent && !page.isRenewing {
                        ProgressView(value: page.progress).progressViewStyle(.linear).accessibilityLabel("网页加载进度")
                    }
                }
                .navigationTitle(route.title)
                .navigationDestination(isPresented: Binding(get: { page?.showsBaths == true }, set: { page?.showsBaths = $0 })) {
                    BathroomView()
                }
                .softTopEdge()
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(isSingle ? "返回" : "关闭网页", systemImage: isSingle ? "chevron.backward" : "xmark", action: close)
                            .accessibilityIdentifier("closeWebPage")
                    }
                    if route.recorder != nil || model.isRecordingPages {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("结束记录", systemImage: "stop.fill") { endRecording() }.buttonStyle(.glassProminent).tint(Palette.action)
                        }
                    }
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        if !isSingle { browserBack }
                        Menu("更多", systemImage: "ellipsis") {
                            if isSingle { browserBack }
                            Button("刷新", systemImage: "arrow.clockwise") { page?.reload() }
                            Button("前进", systemImage: "chevron.right") { page?.goForward() }.disabled(page?.canGoForward != true)
                            Divider()
                            Button((page?.agent ?? route.agent) == .desktop ? "切换到手机版" : "切换到桌面版", systemImage: "rectangle.on.rectangle") {
                                page?.switchAgent()
                            }
                            if let url = page?.url {
                                Button("在浏览器打开", systemImage: "safari") { UIApplication.shared.open(url) }
                            }
                            // 付款的页面不记。
                            if route.recorder == nil, route.page == nil, !model.isRecordingPages {
                                Divider()
                                Button("开始记录", systemImage: "record.circle") { Task { await startRecording() } }
                            }
                        }
                    }
                }
        }
        .accessibilityAction(.escape, close)
        .sheet(isPresented: $reviewsTrace) { TraceReview() }
        .onDisappear {
            guard let page else { return }
            page.close()
            Task { await model.finishWeb(page.web) }
        }
        .onChange(of: page?.notice) { _, notice in
            if let notice { model.notice = notice; page?.notice = nil }
        }
    }

    private var browserBack: some View {
        Button("网页后退", systemImage: "chevron.left") { page?.goBack() }
            .disabled(page?.canGoBack != true)
    }

    private func startRecording() async {
        page?.record(with: await model.startRecordingPages())
        model.notice = "已开始记录，退出网页后仍会继续，完成后轻点“结束记录”"
    }

    private func endRecording() {
        page?.recorder?.stop()
        model.stopRecordingPages()
        reviewsTrace = true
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
