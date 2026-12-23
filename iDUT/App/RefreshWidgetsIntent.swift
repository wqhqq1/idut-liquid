import AppIntents

/// “快捷指令”里能用的操作。放在应用里而不是小组件里，系统会在后台启动应用来执行，不打开界面。
/// 声明成 `LiveActivityIntent`，在后台也能把接下来的课排上灵动岛。
struct RefreshWidgetsIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "刷新小组件"
    static let description = IntentDescription("在后台重新读取玉兰卡余额、当天支出、校园网流量和体育打卡次数，再更新小组件，顺便把接下来的课排上灵动岛。适合放进碰 NFC 标签的自动化里。结果是最新余额。")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        .result(value: try await AppHooks.refreshWidgets?() ?? "")
    }
}
