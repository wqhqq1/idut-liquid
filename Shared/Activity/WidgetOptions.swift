import AppIntents

/// 玉兰卡小组件上能放的按钮。
enum WidgetButton: String, AppEnum {
    case nothing, payCode, waterCode, recharge, networkFee, electricity

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "按钮"
    static let caseDisplayRepresentations: [WidgetButton: DisplayRepresentation] = [
        .nothing: "不显示",
        .payCode: "付款码",
        .waterCode: "用水码",
        .recharge: "玉兰卡充值",
        .networkFee: "网费充值",
        .electricity: "电费充值"
    ]

    /// 按顺序留下要显示的，重复选的只留一个。
    static func shown(_ choices: [WidgetButton]) -> [WidgetButton] {
        choices.reduce(into: []) { shown, button in if button != .nothing, !shown.contains(button) { shown.append(button) } }
    }

    static let usual: [WidgetButton] = [.payCode, .waterCode, .recharge]
}

/// 长按玉兰卡小组件点“编辑小组件”时能改的。中号选按钮，小号地方小，只有充值按钮的开关。
struct BalanceOptions: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "玉兰卡小组件"
    static let description = IntentDescription("选择要显示的按钮。")
    static let isDiscoverable = false

    @Parameter(title: "显示充值按钮", default: true)
    var showsRecharge: Bool

    @Parameter(title: "按钮 1", default: .payCode)
    var first: WidgetButton

    @Parameter(title: "按钮 2", default: .waterCode)
    var second: WidgetButton

    @Parameter(title: "按钮 3", default: .recharge)
    var third: WidgetButton

    @Parameter(title: "按钮 4", default: .nothing)
    var fourth: WidgetButton

    static var parameterSummary: some ParameterSummary {
        When(widgetFamily: .equalTo, .systemMedium) {
            Summary {
                \.$first
                \.$second
                \.$third
                \.$fourth
            }
        } otherwise: {
            Summary { \.$showsRecharge }
        }
    }

    var buttons: [WidgetButton] { WidgetButton.shown([first, second, third, fourth]) }
}

/// 长按校园网小组件点“编辑小组件”时能改的。
struct NetworkOptions: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "校园网小组件"
    static let description = IntentDescription("设置何时显示充值按钮。")
    static let isDiscoverable = false

    @Parameter(title: "显示充值按钮", default: true)
    var showsRecharge: Bool

    @Parameter(title: "网费不足时自动显示", default: true)
    var showsWhenLow: Bool

    static var parameterSummary: some ParameterSummary {
        Summary {
            \.$showsRecharge
            \.$showsWhenLow
        }
    }
}

/// 长按电费小组件点“编辑小组件”时能改的。
struct ElectricityOptions: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "电费小组件"
    static let description = IntentDescription("设置何时显示充值按钮。")
    static let isDiscoverable = false

    @Parameter(title: "显示充值按钮", default: true)
    var showsRecharge: Bool

    @Parameter(title: "电量不足时自动显示", default: true)
    var showsWhenLow: Bool

    static var parameterSummary: some ParameterSummary {
        Summary {
            \.$showsRecharge
            \.$showsWhenLow
        }
    }
}

enum SpendingPeriod: String, AppEnum {
    // 统计周期和看板保留已添加小组件保存的原始值。
    case day, year = "month"
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "统计周期"
    static let caseDisplayRepresentations: [SpendingPeriod: DisplayRepresentation] = [.day: "日支出", .year: "年支出"]
}

enum DashboardItem: String, AppEnum {
    case daily, annual = "monthly", power, traffic, fee, cardBalance, powerLeft, networkLeft, networkBalance, sports, none

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "内容"
    static let caseDisplayRepresentations: [DashboardItem: DisplayRepresentation] = [
        .daily: "图表 · 日支出", .annual: "图表 · 年支出", .power: "图表 · 用电量",
        .traffic: "图表 · 流量", .fee: "图表 · 网费", .cardBalance: "玉兰卡余额",
        .powerLeft: "剩余电量", .networkLeft: "剩余流量", .networkBalance: "网费余额",
        .sports: "体育打卡", .none: "不显示"
    ]

    static let usual: [DashboardItem] = [.daily, .cardBalance, .power, .traffic]
}

protocol ChartOptions {
    var items: [DashboardItem] { get }
    var buttons: [WidgetButton] { get }
}

struct SpendingOptions: WidgetConfigurationIntent, ChartOptions {
    static let title: LocalizedStringResource = "玉兰卡支出"
    static let isDiscoverable = false
    @Parameter(title: "统计周期", default: .day) var period: SpendingPeriod
    static var parameterSummary: some ParameterSummary { Summary { \.$period } }

    var items: [DashboardItem] { [period == .day ? .daily : .annual] }
    var buttons: [WidgetButton] { [] }
}

struct DashboardOptions: WidgetConfigurationIntent, ChartOptions {
    static let title: LocalizedStringResource = "校园看板"
    static let description = IntentDescription("每行可以放一项或两项，选“不显示”会把空间留给其他内容。")
    static let isDiscoverable = false
    @Parameter(title: "左上", default: .daily) var topLeft: DashboardItem
    @Parameter(title: "右上", default: .cardBalance) var topRight: DashboardItem
    @Parameter(title: "左下", default: .power) var bottomLeft: DashboardItem
    @Parameter(title: "右下", default: .traffic) var bottomRight: DashboardItem
    @Parameter(title: "按钮 1", default: .payCode) var first: WidgetButton
    @Parameter(title: "按钮 2", default: .waterCode) var second: WidgetButton
    @Parameter(title: "按钮 3", default: .recharge) var third: WidgetButton
    @Parameter(title: "按钮 4", default: .nothing) var fourth: WidgetButton

    static var parameterSummary: some ParameterSummary {
        Summary {
            \.$topLeft
            \.$topRight
            \.$bottomLeft
            \.$bottomRight
            \.$first
            \.$second
            \.$third
            \.$fourth
        }
    }

    var items: [DashboardItem] { [topLeft, topRight, bottomLeft, bottomRight] }
    var buttons: [WidgetButton] { WidgetButton.shown([first, second, third, fourth]) }
}
