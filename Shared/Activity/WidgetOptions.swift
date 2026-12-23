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
    static let description = IntentDescription("选小组件上放哪些按钮。")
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
    static let description = IntentDescription("选什么时候显示网费充值按钮。")
    static let isDiscoverable = false

    @Parameter(title: "显示充值按钮", default: true)
    var showsRecharge: Bool

    @Parameter(title: "网费快用完时自动显示", default: true)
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
    static let description = IntentDescription("选什么时候显示电费充值按钮。")
    static let isDiscoverable = false

    @Parameter(title: "显示充值按钮", default: true)
    var showsRecharge: Bool

    @Parameter(title: "电快用完时自动显示", default: true)
    var showsWhenLow: Bool

    static var parameterSummary: some ParameterSummary {
        Summary {
            \.$showsRecharge
            \.$showsWhenLow
        }
    }
}
