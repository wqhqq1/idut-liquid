import AppIntents

/// 小组件和灵动岛上的按钮最后都由应用自己来做：有些内容要借网页登录才读得到，小组件里做不了。
///
/// 这几个操作声明成 `LiveActivityIntent`，系统会在后台启动应用来执行，而不是在小组件里执行。
@MainActor
enum AppHooks {
    static var refreshBalance: (() async -> Void)?
    static var refreshSports: (() async -> Void)?
    static var refreshNetwork: (() async -> Void)?
    static var refreshElectricity: (() async -> Void)?
    static var refreshWidgets: (() async throws -> String)?
    static var showWaterCode: (() async throws -> Void)?
    static var toggleWaterCode: ((_ closes: Bool) async throws -> Void)?
    static var endWaterCode: (() async -> Void)?
    static var refreshBath: (() async -> Void)?
    static var endClassIsland: (() async -> Void)?
}

struct RefreshBalanceIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "刷新玉兰卡余额"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        await AppHooks.refreshBalance?()
        ReloadLog().askedByPerson()
        return .result()
    }
}

struct RefreshSportsIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "刷新体育打卡次数"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        await AppHooks.refreshSports?()
        ReloadLog().askedByPerson()
        return .result()
    }
}

struct RefreshNetworkIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "刷新校园网流量"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        await AppHooks.refreshNetwork?()
        ReloadLog().askedByPerson()
        return .result()
    }
}

struct RefreshElectricityIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "刷新剩余电量"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        await AppHooks.refreshElectricity?()
        ReloadLog().askedByPerson()
        return .result()
    }
}

struct ShowWaterCodeIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "洗浴用水码"
    static let description = IntentDescription("在灵动岛显示今天的用水码，未申请时自动申请。")

    @MainActor
    func perform() async throws -> some IntentResult {
        try await AppHooks.showWaterCode?()
        ReloadLog().askedByPerson()
        return .result()
    }
}

/// 小组件和控制中心的按钮用。按钮上写着什么就做什么：写着“关闭”时，就算码早就不在岛上了，也只把按钮变回来，不会又放上去。
struct ToggleWaterCodeIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "显示或关闭用水码"
    static let isDiscoverable = false

    @Parameter(title: "关闭") var closes: Bool

    init() {}
    init(closes: Bool) { self.closes = closes }

    @MainActor
    func perform() async throws -> some IntentResult {
        try await AppHooks.toggleWaterCode?(closes)
        ReloadLog().askedByPerson()
        return .result()
    }
}

/// 锁屏上点一下，显示余额一会儿。只改共用存储，在小组件里就能做完。
struct ShowLockBalanceIntent: AppIntent {
    static let title: LocalizedStringResource = "显示锁屏余额"
    static let isDiscoverable = false
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication

    func perform() async throws -> some IntentResult {
        let store = SharedStore()
        if var snapshot = store.load() {
            snapshot.lockBalanceShownUntil = Date.now + WidgetSnapshot.lockBalanceLasts
            store.save(snapshot)
        }
        ReloadLog().askedByPerson()
        return .result()
    }
}

struct RefreshBathIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "刷新浴室空位"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        await AppHooks.refreshBath?()
        return .result()
    }
}

struct EndWaterCodeIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "关闭用水码"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        await AppHooks.endWaterCode?()
        return .result()
    }
}

/// 收掉正在岛上的课。小组件的进程看不到实时活动，也要交给应用来做。
struct EndClassIslandIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "关闭课程灵动岛"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        await AppHooks.endClassIsland?()
        return .result()
    }
}
