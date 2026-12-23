import SwiftUI
import UIKit

@main
struct IDUTApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model: AppModel
    @AppStorage(Preference.appearance) private var appearance = Appearance.system

    init() {
        let model = AppModel()
        IslandProbe.say("应用启动，看得到：\(IslandProbe.states())")
        if UserDefaults.standard.bool(forKey: "probeIsland") { Task { try? await Task.sleep(for: .seconds(2)); await IslandProbe.run() } }
        _model = State(initialValue: model)
        // 小组件和灵动岛的按钮会让系统在后台启动应用，这时没有界面，只跑下面这几件事。
        AppHooks.refreshBalance = { await model.refreshBalanceFromWidget() }
        AppHooks.refreshSports = { await model.refreshSportsFromWidget() }
        AppHooks.refreshNetwork = { await model.refreshNetworkFromWidget() }
        AppHooks.refreshWidgets = { try await model.refreshWidgetsFromShortcut() }
        AppHooks.showWaterCode = { try await model.showWaterCodeFromWidget() }
        AppHooks.endWaterCode = { await WaterCodeActivity.end() }
        AppHooks.endClassIsland = { await ClassIslandKeeper.closeShown() }
        // 到点上岛时系统也会在后台启动应用，趁这时把上一节收掉，再把后面的课往下排。
        Task {
            await ClassIslandKeeper.tidy()
            model.scheduleClassIsland()
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(Palette.accent)
                .preferredColorScheme(appearance.colorScheme)
        }
    }
}
