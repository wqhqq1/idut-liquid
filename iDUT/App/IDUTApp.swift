import SwiftUI
import UIKit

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
        AppHooks.refreshElectricity = { await model.refreshElectricityFromWidget() }
        AppHooks.refreshWidgets = { try await model.refreshWidgetsFromShortcut() }
        AppHooks.showWaterCode = { try await model.showWaterCodeFromWidget() }
        AppHooks.toggleWaterCode = { closes in try await model.toggleWaterCodeFromWidget(closes: closes) }
        AppHooks.endWaterCode = { await model.endWaterCode() }
        AppHooks.refreshBath = { await model.baths.refresh(in: model, force: true) }
        WaterCodeActivity.watch { model.checkWaterShown() }
        AppHooks.endClassIsland = { await ClassIslandKeeper.closeShown() }
        // 到点上岛和下课时系统也会在后台启动应用，趁这时把下课的收掉，再重新核对后面的课。
        ClassIslandKeeper.watch()
        WakeCall.shared.checkWater = { await model.checkWaterInBackground() }
        WakeCall.shared.connect()
        Task {
            await ClassIslandKeeper.tidy()
            await model.checkWaterInBackground()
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
