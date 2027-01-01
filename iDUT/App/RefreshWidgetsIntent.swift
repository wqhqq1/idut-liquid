import AppIntents

/// “快捷指令”里能用的操作。放在应用里而不是小组件里，系统会在后台启动应用来执行，不打开界面。
/// 声明成 `LiveActivityIntent`，在后台也能把接下来的课排上灵动岛。
struct RefreshWidgetsIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "刷新小组件"
    static let description = IntentDescription("在后台刷新玉兰卡余额、流水和小组件，返回最新余额。可用于钱包通知或 NFC 自动化。")
    static var supportedModes: IntentModes { .background }
    #if compiler(>=6.4)
    @available(iOS 27.0, *)
    static var allowedExecutionTargets: IntentExecutionTargets { .main }
    #endif

    @Dependency private var model: AppModel

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let log = ReloadLog()
        log.noteShortcut(.started)
        do {
            let output = try await model.refreshWidgetsFromShortcut()
            log.noteShortcut(output.readTrades ? .completed : .balanceOnly)
            return .result(value: output.amount)
        } catch {
            if case SchoolError.needLogin = error { log.noteShortcut(.needsLogin) }
            else if error is CancellationError { log.noteShortcut(.cancelled) }
            else { log.noteShortcut(.failed) }
            throw error
        }
    }
}
