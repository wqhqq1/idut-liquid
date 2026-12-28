import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    private var sheetSize = SheetSize()
    @Environment(\.scenePhase) private var scenePhase
    @State private var replay = ChartReplay()

    var body: some View {
        @Bindable var bindable = model
        Group {
            if model.mode == .signedOut {
                WelcomeView()
            } else {
                MainTabs()
            }
        }
        .environment(\.chartCycle, replay.cycle)
        .animation(.smooth(duration: 0.35), value: model.mode)
        .overlay(alignment: .top) { NoticeBanner() }
        .sheet(isPresented: $bindable.isSigningIn) { SignInView() }
        .sheet(item: $bindable.sheet) { SheetPage(sheet: $0, fullHeight: sheetSize.fullHeight) }
        .fullScreenCover(item: $bindable.web) { route in WebPageView(route: route) }
        .task { await model.start() }
        .onOpenURL { model.follow($0) }
        .onChange(of: QuickActionRelay.shared.pending, initial: true) { _, id in
            guard let id else { return }
            QuickActionRelay.shared.pending = nil
            model.run(id)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                replay.leave(at: AppClock.now)
                #if DEBUG
                AppClock.simulateBreak()
                #endif
            }
            guard phase == .active else { return }
            replay.resume(at: AppClock.now)
            model.loadMissedCache()
            Task { await model.renewLoginIfNeeded() }
            Task { await model.refreshMoneyIfStale() }
            Task { await model.rereadFailed() }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { Task { await model.askForNotices() } }
        }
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
