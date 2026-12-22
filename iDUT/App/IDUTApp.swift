import SwiftUI
import UIKit

@main
struct IDUTApp: App {
    @State private var model: AppModel
    @AppStorage(Preference.appearance) private var appearance = Appearance.system

    init() {
        let model = AppModel()
        _model = State(initialValue: model)
        // 小组件和灵动岛的按钮会让系统在后台启动应用，这时没有界面，只跑下面这几件事。
        AppHooks.refreshBalance = { await model.refreshBalanceFromWidget() }
        AppHooks.showWaterCode = { _ = try await model.showWaterCode() }
        AppHooks.endWaterCode = { await WaterCodeActivity.end() }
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
