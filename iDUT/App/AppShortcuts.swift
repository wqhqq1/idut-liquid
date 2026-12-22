import AppIntents

/// 在快捷指令、Siri 和操作按钮里可以直接用。
struct IDUTShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ShowWaterCodeIntent(),
            phrases: ["\(.applicationName)用水码", "用\(.applicationName)申请用水码"],
            shortTitle: "用水码", systemImageName: "shower.fill"
        )
    }
}
