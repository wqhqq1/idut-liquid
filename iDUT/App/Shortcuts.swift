import AppIntents

/// “快捷指令”里能用的操作。放在应用里而不是小组件里，系统会在后台启动应用来执行，不打开界面。
struct RefreshWidgetsIntent: AppIntent {
    static let title: LocalizedStringResource = "刷新小组件"
    static let description = IntentDescription("在后台重新读取玉兰卡余额、当天支出和体育打卡次数，再更新小组件。适合放进碰 NFC 标签的自动化里。结果是最新余额。")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        .result(value: try await AppHooks.refreshWidgets?() ?? "")
    }
}

struct IDUTShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: RefreshWidgetsIntent(), phrases: ["用\(.applicationName)刷新小组件", "\(.applicationName)刷新小组件"],
            shortTitle: "刷新小组件", systemImageName: "arrow.clockwise"
        )
    }
}

enum ShortcutProblem: Error, CustomLocalizedStringResourceConvertible {
    case signedOut, unread(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .signedOut: "先打开 i大工 登录，才能刷新小组件"
        case .unread(let reason): "没读到余额：\(reason)"
        }
    }
}
