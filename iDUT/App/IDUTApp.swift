import SwiftUI
import UIKit
import UserNotifications

@main
struct IDUTApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model: AppModel
    @AppStorage(Preference.appearance) private var appearance = Appearance.system

    init() {
        let model = AppModel()
        _model = State(initialValue: model)
        // 小组件和灵动岛的按钮会让系统在后台启动应用，这时没有界面，只跑下面这几件事。
        AppHooks.refreshBalance = { await model.refreshBalanceFromWidget() }
        AppHooks.refreshSports = { await model.refreshSportsFromWidget() }
        AppHooks.refreshNetwork = { await model.refreshNetworkFromWidget() }
        AppHooks.refreshWidgets = { try await model.refreshWidgetsFromShortcut() }
        AppHooks.showWaterCode = { try await model.showWaterCodeFromWidget() }
        AppHooks.endWaterCode = { await WaterCodeActivity.end() }
        AppHooks.endClassIsland = { await ClassIslandKeeper.closeShown() }
        // 到点上岛和下课时系统也会在后台启动应用，趁这时把下课的收掉，再重新核对后面的课。
        ClassIslandKeeper.watch()
        Task {
            let center = UNUserNotificationCenter.current()
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .provisional])) ?? false
            NSLog("idutprobe 应用 问权限 \(granted)")
            while true {
                let ids = await center.deliveredNotifications().map(\.request.identifier).sorted(), waiting = await center.pendingNotificationRequests().map(\.identifier).sorted()
                NSLog("idutprobe 应用看到已送达 \(ids) 排着 \(waiting)")
                try? await Task.sleep(for: .seconds(8))
            }
        }
        WakeCall.shared.connect()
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
