import AppIntents

/// 钱包自动化只需要在主应用后台刷新数据，不申请启动实时活动。
struct RefreshWidgetsIntent: AppIntent {
    static let title: LocalizedStringResource = "刷新小组件"
    static let description = IntentDescription("在后台刷新玉兰卡余额、流水和小组件，返回最新余额。可用于钱包通知或 NFC 自动化。")
    static var supportedModes: IntentModes { .background }
    #if compiler(>=6.4)
    @available(iOS 27.0, *)
    static var allowedExecutionTargets: IntentExecutionTargets { .main }
    #endif

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let log = ReloadLog()
        log.noteShortcut(.started)
        do {
            let output = try await AppModel.application.refreshWidgetsFromShortcut()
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
