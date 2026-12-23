import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @Namespace private var sheets

    var body: some View {
        @Bindable var bindable = model
        Group {
            if model.mode == .signedOut {
                WelcomeView()
            } else {
                MainTabs()
            }
        }
        .animation(.smooth(duration: 0.35), value: model.mode)
        .overlay(alignment: .top) { NoticeBanner() }
        .sheet(isPresented: $bindable.isSigningIn) { SignInView() }
        .sheet(item: $bindable.sheet) { sheet in
            switch sheet {
            case .payCode: PayCodeView()
            case .recharge: RechargeView().modifier(SheetGrowth(source: model.sheetSource, space: sheets))
            }
        }
        .fullScreenCover(item: $bindable.web) { route in WebPageView(route: route) }
        .environment(\.sheetSpace, sheets)
        .task { await model.start() }
        .onOpenURL { model.follow($0) }
        .onChange(of: QuickActionRelay.shared.pending, initial: true) { _, id in
            guard let id else { return }
            QuickActionRelay.shared.pending = nil
            model.run(id)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.refreshMoneyIfStale() } }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { Task { await model.askForNotices() } }
        }
    }
}

extension EnvironmentValues {
    /// 弹窗和打开它的按钮要在同一个命名空间里，系统才能把两者连起来做动画。
    @Entry var sheetSpace: Namespace.ID?
}

extension View {
    /// 标出弹窗是从这个按钮里长出来的，名字和 `model.run(_:from:)` 里的一致。
    func sheetSource(_ name: String) -> some View { modifier(SheetSource(name: name)) }
}

private struct SheetSource: ViewModifier {
    var name: String
    @Environment(\.sheetSpace) private var space

    func body(content: Content) -> some View {
        if let space { content.matchedTransitionSource(id: name, in: space) } else { content }
    }
}

/// 系统自带的变形动画：按钮变成弹窗，关掉时缩回按钮。
private struct SheetGrowth: ViewModifier {
    var source: String?
    var space: Namespace.ID

    func body(content: Content) -> some View {
        if let source { content.navigationTransition(.zoom(sourceID: source, in: space)) } else { content }
    }
}

private struct MainTabs: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var bindable = model
        TabView(selection: $bindable.tab) {
            Tab("首页", systemImage: "house.fill", value: AppTab.home) { HomeView() }
            Tab("课表", systemImage: "calendar", value: AppTab.timetable) { TimetableView() }
            Tab("服务", systemImage: "square.grid.2x2.fill", value: AppTab.services) { ServicesView() }
            Tab("我的", systemImage: "person.fill", value: AppTab.profile) { ProfileView() }
            Tab(value: AppTab.search, role: .search) { SearchView() }
        }
        .tabViewStyle(.sidebarAdaptable)
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory { NextClassBar(model: model) }
    }
}

/// 顶部的一句话提示。
struct NoticeBanner: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            if let notice = model.notice {
                Text(notice)
                    .font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .glassEffect(.regular, in: .capsule)
                    .padding(.horizontal, 24)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task(id: notice) {
                        try? await Task.sleep(for: .seconds(max(2.6, Double(notice.count) * 0.18)))
                        if !Task.isCancelled { model.notice = nil }
                    }
            }
        }
        .animation(.smooth(duration: 0.3), value: model.notice)
        .sensoryFeedback(.selection, trigger: model.notice)
    }
}
