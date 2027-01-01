import Observation
import SwiftUI
import UIKit
import WebKit
import WidgetKit

enum AppTab: String, Hashable {
    case home, timetable, services, profile, search
}

/// 首页上可以推进去的页面。
enum HomePage: String, Hashable {
    case exams, card, baths, network, electricity, lowBalance, classIsland, widgets, shortcuts, homeActions, homeCards, sports, sportsReads, widgetReads, reminders, about
}

/// 从哪里都能弹出来的页面。
enum AppSheet: String, Identifiable {
    case payCode, recharge, network, electricity
    var id: String { rawValue }
}

/// 一份会从学校刷新的内容。刷新失败时旧内容还在，只多一句说明。
struct Loadable<Value> {
    var value: Value?
    var updatedAt: Date?
    var isLoading = false
    var error: SchoolError?

    var isFirstLoad: Bool { value == nil && isLoading }
}

struct WebRoute: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var url: String
    /// 学校服务要在打开的那一刻带上最新的令牌。
    var service: SchoolService?
    var agent = WebAgent.campus
    /// 只对玉兰卡有用：登录卡系统后再跳到的页面。
    var cardPage: SchoolLinks.CardPage?
    /// 用户主动录制网页过程时才有。
    var recorder: PageRecorder?
    /// 不打开地址，直接显示这段网页。银行付款用。
    var page: String?
    /// 上面那段网页算是哪个地址的。
    var pageAddress = SchoolClient.rechargePage

    /// 演示用：停在登录页，换好登录状态以后打开另一页。
    static let expiredLogin = WebRoute(
        title: "登录过期演示", url: "data:text/html;charset=utf-8,<meta name=viewport content='width=device-width'><h2>重新登录好了</h2>",
        page: "<meta name=viewport content='width=device-width'><h2>统一身份认证</h2>", pageAddress: "https://sso.dlut.edu.cn/cas/login"
    )

    static func == (left: WebRoute, right: WebRoute) -> Bool { left.id == right.id }
}

@MainActor
@Observable
final class AppModel {
    /// 后台快捷指令和界面可能先后启动。都在主线程按需取得同一个登录会话。
    static let application = AppModel()

    enum Mode { case signedOut, demo, signedIn }

    private(set) var mode = Mode.signedOut
    private(set) var name = ""
    private(set) var studentNumber = ""

    private(set) var timetable = Loadable<Timetable>()
    /// 自己加的课。
    private(set) var ownCourses: [OwnCourse] = []
    private(set) var exams = Loadable<ExamBoard>()
    private(set) var balance = Loadable<CardBalance>()
    private(set) var services = Loadable<[SchoolService]>()
    private(set) var spendingHistory = SpendingHistory()
    private(set) var readingMonths = false
    private(set) var monthsError: String?
    private(set) var trades = Loadable<TradeLog>()
    private(set) var network = Loadable<NetworkFee>()
    private(set) var usage = Loadable<NetworkUsage>()
    private(set) var electricity = Loadable<Electricity>()
    /// 记下的历次流量和剩余电量，算每天用多少。
    private(set) var trafficReadings: [TrafficReading] = []
    private(set) var powerReadings: [PowerReading] = []
    /// 少到什么程度算不足，不足时发不发通知。
    private(set) var lowLimits = LowLimits()
    private(set) var notifiesLow = true
    private(set) var notifiesSpending = true
    var openedSpending: SpendingNotice?
    @ObservationIgnored private var pendingSpendingID: String?
    /// 用户筛选的日期和筛出来的流水。没有筛选时为空。
    private(set) var tradeRange: TradeRange?
    private(set) var rangedTrades = Loadable<TradeLog>()
    private(set) var sports = Loadable<SportsCount>()
    private(set) var pinned: [String] = []
    private(set) var remindsExams = true
    /// 课前自动上灵动岛，提前几分钟。
    private(set) var showsClassIsland = true
    private(set) var classIslandMinutes = ClassAlert.usual
    /// 下课时叫醒应用来收掉，要多占一个名额。
    /// 系统里已经排好的课，设置页显示用。
    private(set) var islandWaiting: [ClassAlert] = []
    /// 排不上岛、改用普通通知的课。
    private(set) var noticeWaiting: [ClassAlert] = []
    private(set) var examReminders = ExamReminder.usual
    private var actionIDs: [ActionPlace: [String]] = [:]
    private(set) var homeCards = HomeCard.allCases
    /// 今天的洗浴用水码。
    private(set) var waterCode: WaterCode?
    private var waterNotice: WaterNotice?
    /// 用水码现在在不在灵动岛上。
    private(set) var isWaterShown = false
    @ObservationIgnored private var chase: Task<Void, Never>?
    private(set) var isFetchingWaterCode = false
    /// 浴室的开放时间，读到学校给的之前先按平时的来。
    private(set) var bathroom = Bathroom.usual
    let baths = BathStore()

    var tab = AppTab.home
    var homePath: [HomePage] = []
    var web: WebRoute?
    var sheet: AppSheet?
    /// 按钮自己弹出来的弹窗，开着哪一个。
    var buttonSheet: AppSheet?
    var isSigningIn = false
    /// 一句短提示，几秒后自动消失。
    var notice: String?

    @ObservationIgnored private let client: SchoolClient
    @ObservationIgnored private let store = KeychainStore(.app)
    /// 提醒一批一批地排，后面的等前面的排完。
    @ObservationIgnored private var alarms: Task<Void, Never>?
    @ObservationIgnored private var islands: Task<Void, Never>?
    /// 上一次借网页登录体育平台的时间。
    @ObservationIgnored private var sportsEnteredAt = Date.distantPast
    @ObservationIgnored private var sportsAttempt: SportsAttempt?
    /// 正在进行的这次只用上次的凭据，不会重新登录。
    @ObservationIgnored private var readsSportsQuickly = false
    @ObservationIgnored private var hasTriedLearningSports = false
    /// 用户在网页的菜单里打开了记录。
    private(set) var isRecordingPages = false
    @ObservationIgnored private var pageRecording: PageRecorder?
    @ObservationIgnored private var isRestored = false
    @ObservationIgnored private var shortcutTask: Task<ShortcutRefresh.Output, Error>?
    @ObservationIgnored private var hasStarted = false
    @ObservationIgnored private var failuresReadAt = Date.distantPast
    @ObservationIgnored private var missesCache = false
    @ObservationIgnored private let cache = LocalCache()
    @ObservationIgnored private let shared = SharedStore()
    @ObservationIgnored private let defaults = UserDefaults.standard

    init() {
        let clientID = defaults.string(forKey: Preference.clientID) ?? UUID().uuidString
        defaults.set(clientID, forKey: Preference.clientID)
        client = SchoolClient(
            transport: URLSessionTransport(), store: store, encryptor: SchoolEncryptor(),
            device: DeviceProfile(clientID: clientID, systemVersion: UIDevice.current.systemVersion, model: UIDevice.current.model),
            cardCipher: CardCipher()
        )
        pinned = defaults.stringArray(forKey: Preference.pinned) ?? []
        for place in ActionPlace.allCases { actionIDs[place] = defaults.stringArray(forKey: place.key) }
        homeCards = HomeCard.parse(defaults.stringArray(forKey: Preference.homeCards))
        if let data = defaults.data(forKey: Preference.lowLimits), let saved = try? JSONDecoder().decode(LowLimits.self, from: data) { lowLimits = saved }
        notifiesLow = defaults.object(forKey: Preference.notifiesLow) as? Bool ?? true
        notifiesSpending = defaults.object(forKey: Preference.notifiesSpending) as? Bool ?? true
        addElectricityOnce()
        if !defaults.bool(forKey: Preference.addedTrends) {
            defaults.set(true, forKey: Preference.addedTrends)
            if defaults.stringArray(forKey: Preference.homeCards) != nil, !homeCards.contains(.trends) {
                homeCards.insert(.trends, at: 0)
                defaults.set(homeCards.map(\.rawValue), forKey: Preference.homeCards)
            }
        }
        isRecordingPages = defaults.bool(forKey: Preference.recordsPages)
        showsClassIsland = defaults.object(forKey: Preference.showsClassIsland) as? Bool ?? true
        classIslandMinutes = defaults.object(forKey: Preference.classIslandMinutes) as? Int ?? ClassAlert.usual
        remindsExams = defaults.object(forKey: Preference.remindsExams) as? Bool ?? true
        if let minutes = defaults.array(forKey: Preference.examReminders) as? [Int] { examReminders = minutes.map { ExamReminder(minutes: $0) } }
        sheet = defaults.string(forKey: Preference.startSheet).flatMap(AppSheet.init)
        if let start = defaults.string(forKey: Preference.startTab).flatMap(AppTab.init) { tab = start }
        if let page = defaults.string(forKey: Preference.startPage).flatMap(HomePage.init) { homePath = [page] }
        isSigningIn = defaults.bool(forKey: Preference.startSignIn)
        if defaults.bool(forKey: Preference.startExpiredWeb) { web = .expiredLogin }
        if defaults.bool(forKey: Preference.demo) {
            enterDemo()
        } else if let session = store.loadSession() {
            // 先用上次的内容把界面铺好，再联网刷新，这样不会闪一下欢迎页。
            apply(session)
            loadCache()
        }
    }

    // MARK: 登录状态

    func start() async {
        await WaterCodeActivity.removeExpired(at: AppClock.now)
        if let trial = defaults.string(forKey: Preference.startClassTrial) { try? await ClassIsland.test(startsNow: trial == "now") }
        if defaults.bool(forKey: Preference.startWaterCode) { _ = try? await showWaterCode() }
        if let wait = defaults.string(forKey: Preference.startWaterEnd).flatMap(Double.init) {
            try? await Task.sleep(for: .seconds(wait))
            await endWaterCode()
        }
        await restoreSession()
        updateIconMenu()
        guard mode == .signedIn, !hasStarted else { return }
        hasStarted = true
        scheduleExamAlarms()
        scheduleClassIsland()
        await refreshAll()
    }

    /// 从钥匙串恢复登录，只做一次。小组件的按钮可能比界面先启动应用，所以单独放。
    private func restoreSession() async {
        guard mode == .signedIn, !isRestored else { return }
        isRestored = true
        _ = await client.restore()
    }

    func refreshBalanceFromWidget() async {
        await queueClasses()
        await restoreSession()
        await refreshMoney()
    }

    /// 钱包自动化有时会连续触发几次，同一轮只读一次学校接口。
    func refreshWidgetsFromShortcut() async throws -> ShortcutRefresh.Output {
        try Task.checkCancellation()
        if let shortcutTask { return try await shortcutTask.value }
        if mode == .signedOut, let session = store.loadSession() {
            apply(session)
            loadCache()
        }
        guard mode == .signedIn else { throw SchoolError.needLogin("请先在 i大工 中登录") }
        let account = studentNumber
        let task = Task { try await runShortcutRefresh(account: account) }
        shortcutTask = task
        defer { if shortcutTask == task { shortcutTask = nil } }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    private func runShortcutRefresh(account: String) async throws -> ShortcutRefresh.Output {
        let progress = ReloadLog()
        progress.noteShortcut(.restoringSession)
        await restoreSession()
        try Task.checkCancellation()
        guard mode == .signedIn, studentNumber == account else { throw SchoolError.needLogin("请重新登录") }
        // 锁屏时可能只读得到小组件的余额，小组件也可能比应用更新。
        let local = WidgetSnapshot(balance: balance.value, balanceReadAt: balance.updatedAt)
        let previous = (shared.load().map { local.keepingNewer(from: $0) } ?? local).balance?.amount
        defer { reloadWidgets() }
        progress.noteShortcut(.readingCard)
        let output = try await ShortcutRefresh().run(previous: previous) { [self] in
            let lastRead = balance.updatedAt
            await rereadBalance()
            guard mode == .signedIn, studentNumber == account else { return .failure(.needLogin("请重新登录")) }
            if let error = balance.error { return .failure(error) }
            guard let amount = balance.value?.amount, balance.updatedAt != lastRead else {
                return .failure(.unavailable("未读到新余额，请稍后重试"))
            }
            if !Task.isCancelled { progress.noteShortcut(.balanceRead) }
            return .success(amount)
        } trades: { [self] in
            let previous = trades.value
            if trades.isLoading {
                while trades.isLoading, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(100)) }
            } else {
                await refreshTrades(allowWebLogin: false)
            }
            guard let log = trades.value, log.until != previous?.until, trades.error == nil else { return .unavailable }
            guard let previous else { return .unchanged }
            return log.trades.first != previous.trades.first ? .changed : .unchanged
        } other: { [self] in
            async let network: Void = refreshNetwork(allowWebLogin: false)
            async let power: Void = refreshElectricity()
            async let sports: Void = refreshSportsFromWidget()
            _ = await (network, power, sports)
        }
        guard mode == .signedIn, studentNumber == account else { throw SchoolError.needLogin("请重新登录") }
        return output
    }

    func signIn(studentNumber: String, password: String, captcha: String, remember: Bool) async throws {
        let session = try await client.login(
            studentNumber: studentNumber, password: password, captcha: captcha, remember: remember
        )
        if mode == .demo { resetContent() }
        apply(session)
        isSigningIn = false
        updateIconMenu()
        Task { await refreshAll() }
    }

    func captchaImage(studentNumber: String) async -> String? {
        await client.captchaImage(studentNumber: studentNumber)
    }

    func signOut() async {
        web = nil
        if mode == .signedIn {
            LowAlarm.configureSpending(account: nil)
            await client.signOut()
            cache.clear()
            WebSession.reset()
            stopRecordingPages()
            PageRecorder.discard()
            shared.clear()
            ReloadLog().clear()
            PowerLog().clear()
            TrafficLog().clear()
            SpendingHistory.clear()
            await LowAlarm.shared.clear()
            store.saveSports(nil)
            defaults.removeObject(forKey: Preference.pinned)
            for place in ActionPlace.allCases { defaults.removeObject(forKey: place.key) }
            actionIDs = [:]
            defaults.removeObject(forKey: Preference.homeCards)
            homeCards = HomeCard.allCases
        }
        await WaterCodeActivity.end()
        resetContent()
        mode = .signedOut
        scheduleExamAlarms()
        scheduleClassIsland()
        updateIconMenu()
        reloadWidgets()
    }

    func enterDemo() {
        let now = AppClock.now
        mode = .demo
        name = DemoData.name
        studentNumber = DemoData.studentNumber
        timetable = Loadable(value: DemoData.timetable(now: now), updatedAt: now)
        ownCourses = [DemoData.ownCourse]
        exams = Loadable(value: DemoData.exams(now: now), updatedAt: now)
        balance = Loadable(value: DemoData.balance, updatedAt: now)
        services = Loadable(value: DemoData.services, updatedAt: now)
        spendingHistory = .demo(at: now)
        trades = Loadable(value: DemoData.trades(now: now), updatedAt: now)
        sports = Loadable(value: DemoData.sports(now: now), updatedAt: now)
        network = Loadable(value: SampleData.network(now: now), updatedAt: now)
        usage = Loadable(value: SampleData.usage(now: now), updatedAt: now)
        electricity = Loadable(value: SampleData.electricity(now: now), updatedAt: now)
        trafficReadings = SampleData.traffic(now: now)
        powerReadings = SampleData.readings(now: now)
        pinned = Array(DemoData.services.prefix(8).map(\.id))
        publish()
        if defaults.string(forKey: Preference.startTradeFilter) == "range" {
            Task { await showTrades(in: TradePeriod.lastWeek.range(now: now)) }
        }
    }

    private func apply(_ session: SchoolSession) {
        mode = .signedIn
        name = session.name ?? "同学"
        studentNumber = session.studentNumber
        LowAlarm.configureSpending(account: notifiesSpending ? studentNumber : nil)
    }

    private func resetContent() {
        shortcutTask?.cancel()
        shortcutTask = nil
        baths.reset()
        timetable = Loadable()
        ownCourses = []
        exams = Loadable()
        balance = Loadable()
        services = Loadable()
        spendingHistory = SpendingHistory()
        pendingSpendingID = nil
        openedSpending = nil
        monthsError = nil
        trades = Loadable()
        tradeRange = nil
        rangedTrades = Loadable()
        sports = Loadable()
        network = Loadable()
        usage = Loadable()
        electricity = Loadable()
        trafficReadings = []
        powerReadings = []
        sheet = nil
        pinned = []
        waterCode = nil
        waterNotice = nil
        homePath = []
        tab = .home
    }

    /// 已经有内容的不动，只补空着的。
    private func loadCache() {
        func restore<Value: Codable>(_ content: inout Loadable<Value>, _ key: LocalCache.Key) {
            guard content.value == nil, let entry = cache.load(key, as: Value.self) else { return }
            content.value = entry.value
            content.updatedAt = entry.savedAt
        }
        restore(&timetable, .timetable)
        if ownCourses.isEmpty { ownCourses = cache.load(.ownCourses, as: [OwnCourse].self)?.value ?? [] }
        restore(&exams, .exams)
        restore(&balance, .balance)
        restore(&services, .services)
        restore(&trades, .trades)
        spendingHistory = .load()
        if let log = trades.value, let end = log.until {
            spendingHistory.record(log.trades, in: TradeRange(from: log.since, to: end))
        }
        restore(&sports, .sports)
        restore(&network, .network)
        restore(&usage, .usage)
        if let current = usage.value { TrafficLog().add(current) }
        trafficReadings = TrafficLog().load()
        restore(&electricity, .electricity)
        baths.restore(from: cache)
        powerReadings = PowerLog().load()
        if waterCode == nil { waterCode = cache.load(.waterCode, as: WaterCode.self)?.value }
        if waterCode?.isValid(at: AppClock.now) == false { waterCode = nil }
        missesCache = cache.isLocked
        publish()
    }

    /// 锁着屏被系统叫醒时读不到缓存，等真正打开应用再读一遍。
    ///
    /// 手机重启后还没解过锁时连登录状态也读不到，看着像没登录，这里一起补上。
    func loadMissedCache() {
        if mode == .signedOut, let session = store.loadSession() {
            apply(session)
            loadCache()
            Task { await start() }
            return
        }
        if missesCache, mode == .signedIn { loadCache() }
    }

    /// 把课表、余额和当天支出交给小组件。
    func publish() {
        var snapshot = WidgetSnapshot(
            timetable: schedule, balance: balance.value, balanceReadAt: balance.updatedAt,
            spending: trades.value?.spending, sports: sports.value, network: network.value, usage: usage.value, electricity: widgetPower,
            isDemo: mode == .demo, waterNotice: waterNotice, waterShownUntil: WaterCodeActivity.shownUntil,
            alwaysShowsLockBalance: defaults.bool(forKey: Preference.alwaysShowsLockBalance), limits: lowLimits, notifiesLow: notifiesLow
        )
        let saved = shared.load()
        if let saved { snapshot = snapshot.keepingNewer(from: saved) }
        let isWaterNew = saved?.waterShownUntil != snapshot.waterShownUntil || saved?.waterNotice != snapshot.waterNotice
        if shared.save(snapshot) {
            if isWaterNew { ReloadLog().askedForWater() }
            reloadWidgets()
            if isWaterNew { chaseWidgets() }
        }
        if mode == .signedIn { Task { await LowAlarm.shared.check() } }
    }

    /// 哪间宿舍只在应用里显示。
    private var widgetPower: Electricity? {
        var power = electricity.value
        power?.room = nil
        power?.building = nil
        return power
    }

    /// 先记一笔再叫小组件更新，这样统计里不会把它当成自动更新。
    private func reloadWidgets() {
        ReloadLog().askedByPerson()
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadControls(ofKind: WidgetKind.waterControl)
    }

    // MARK: 刷新

    /// 下拉刷新用。界面更新时系统可能取消下拉手势的任务，放进独立任务里就不会半途而废。
    func pullToRefresh(_ work: @escaping @MainActor (AppModel) async -> Void) async {
        await Task { await work(self) }.value
    }

    func refreshAll() async {
        guard mode == .signedIn else { return }
        async let card: Void = refreshMoney()
        async let list: Void = refreshServices()
        // 课表和考试共用教务登录，先后进行，避免同时续票。
        await refreshTimetable()
        await refreshExams()
        _ = await (card, list)
        // 登录体育平台要十几秒，不让下拉刷新的圈跟着等，卡片上自己会写“正在更新”。
        Task { await refreshSportsQuietly(asked: true) }
    }

    func refreshTimetable() async {
        let client = self.client
        await refresh(\.timetable, cacheKey: .timetable) { try await client.timetable() }
        scheduleClassIsland()
    }

    // MARK: 课前上岛

    func setShowsClassIsland(_ isOn: Bool) {
        showsClassIsland = isOn
        defaults.set(isOn, forKey: Preference.showsClassIsland)
        scheduleClassIsland()
    }

    func setClassIslandMinutes(_ minutes: Int) {
        classIslandMinutes = minutes
        defaults.set(minutes, forKey: Preference.classIslandMinutes)
        scheduleClassIsland()
    }

    /// 接下来几天要上岛的课。
    func upcomingClasses(now: Date) -> [ClassAlert] {
        schedule.map { ClassAlert.upcoming(in: $0, minutesBefore: classIslandMinutes, now: now) } ?? []
    }

    /// 课表、设置或登录状态变了，或者每次打开应用，都重排一遍。系统一次只让排几节，要常常补。
    func scheduleClassIsland() {
        let earlier = islands
        islands = Task {
            await earlier?.value
            // 演示和自动截图时不碰系统里的。
            guard mode != .demo else { return }
            // 课表还没读到时先不动，免得把排好的都取消了。
            let isOff = mode == .signedOut || !showsClassIsland
            guard isOff || schedule != nil else { return }
            let rest = await ClassIsland.sync(isOff ? [] : upcomingClasses(now: .now))
            islandWaiting = ClassIsland.waiting
            noticeWaiting = await ClassNotice.schedule(rest)
        }
    }

    /// 余额小组件的按钮通过 LiveActivityIntent 执行，可以在后台补排接下来的课程。
    private func queueClasses() async {
        scheduleClassIsland()
        await islands?.value
    }

    // MARK: 自己加的课

    /// 要显示的课表：学校的加上自己加的。
    var schedule: Timetable? { timetable.value?.adding(ownCourses) }

    func ownCourse(of meeting: CourseMeeting) -> OwnCourse? { ownCourses.first { $0.id == meeting.ownID } }

    func save(_ course: OwnCourse) {
        if let index = ownCourses.firstIndex(where: { $0.id == course.id }) { ownCourses[index] = course } else { ownCourses.append(course) }
        keepOwnCourses()
    }

    func remove(_ course: OwnCourse) {
        ownCourses.removeAll { $0.id == course.id }
        keepOwnCourses()
    }

    private func keepOwnCourses() {
        if mode == .signedIn { cache.save(ownCourses, .ownCourses, at: AppClock.now) }
        publish()
        scheduleClassIsland()
    }

    // MARK: 刷新余额和流量

    /// 余额、流水、网费、流量和电费一起读，当天支出从流水里算。
    func refreshMoney() async {
        async let log: Void = refreshTrades()
        async let internet: Void = refreshNetwork()
        async let power: Void = refreshElectricity()
        await refreshBalance()
        _ = await (log, internet, power)
    }

    /// 本月流量和网费余额。
    func refreshNetwork(allowWebLogin: Bool = true) async {
        async let fee: Void = refreshNetworkFee()
        await refresh(\.usage, cacheKey: .usage, onSuccess: { value in
            TrafficLog().add(value)
            self.trafficReadings = TrafficLog().load()
        }) { [self] in
            do {
                return try await client.networkUsage()
            } catch let error as SchoolError {
                guard allowWebLogin, case .unavailable = error, await !client.hasNetworkHelp else { throw error }
                // 没能直接进去，借看不见的网页进一次，再把登录状态拿回来。
                await prepareWeb()
                try await NetworkDoor().open()
                await client.absorb(await WebSession.pull())
                await client.adoptNetworkHelp()
                return try await client.networkUsage()
            }
        }
        await fee
    }

    func refreshNetworkFromWidget() async {
        await restoreSession()
        await refreshNetwork()
    }

    /// 宿舍的剩余电量。
    func refreshElectricity() async {
        let client = self.client, campus = electricity.value?.campus
        await refresh(\.electricity, cacheKey: .electricity) { try await client.electricity(in: campus, now: AppClock.now) }
        notePower()
    }

    func refreshElectricityFromWidget() async {
        await restoreSession()
        await refreshElectricity()
    }

    private func notePower() {
        guard mode == .signedIn else { return }
        if let power = electricity.value { PowerLog().add(power) }
        // 小组件自己也在记，一起读回来。
        powerReadings = PowerLog().load()
    }

    /// 某一样是不是快用完了。没读到时不算。
    func isLow(_ bill: Bill) -> Bool {
        WidgetSnapshot(balance: balance.value, network: network.value, usage: usage.value, electricity: electricity.value, limits: lowLimits).isLow(bill, at: AppClock.now) == true
    }

    func setLowLimits(_ limits: LowLimits) {
        lowLimits = limits
        if mode == .signedIn, let data = try? JSONEncoder().encode(limits) { defaults.set(data, forKey: Preference.lowLimits) }
        publish()
    }

    func setNotifiesLow(_ isOn: Bool) {
        notifiesLow = isOn
        if mode == .signedIn { defaults.set(isOn, forKey: Preference.notifiesLow) }
        // 关掉再打开就当重新开始，还不足的会再提醒一次。
        Task {
            if !isOn { await LowAlarm.shared.clear() }
            publish()
        }
    }

    func setNotifiesSpending(_ isOn: Bool) {
        notifiesSpending = isOn
        if !isOn { pendingSpendingID = nil }
        guard mode == .signedIn else { return }
        defaults.set(isOn, forKey: Preference.notifiesSpending)
        LowAlarm.configureSpending(account: isOn ? studentNumber : nil)
    }

    /// 网费余额。优先用充值页面那边的数，那边读不到时用网络自助写的。
    var networkBalance: String? { network.value?.amount ?? usage.value?.balance }

    /// 网费没读到也不在界面上报错，充值页面里会说原因。
    private func refreshNetworkFee() async {
        let client = self.client, campus = network.value?.campus
        await refresh(\.network, cacheKey: .network) { try await client.networkFee(in: campus, now: AppClock.now) }
    }

    /// 在网费或电费充值里看到了更新的余额，或者换了校区。
    func keep(_ desk: RechargeDesk) {
        if mode == .signedIn, desk.kind == .electricity, let campus = desk.campus, let left = desk.balance {
            let power = Electricity(left: left, campus: campus, room: desk.room, readAt: AppClock.now, building: desk.building)
            electricity = Loadable(value: power, updatedAt: power.readAt)
            cache.save(power, .electricity, at: power.readAt)
            notePower()
            return publish()
        }
        guard mode == .signedIn, let fee = NetworkFee(desk, readAt: AppClock.now) else { return }
        network = Loadable(value: fee, updatedAt: fee.readAt)
        cache.save(fee, .network, at: fee.readAt)
        publish()
    }

    /// 从后台回到应用时，超过五分钟没更新就再读一次。
    func refreshMoneyIfStale() async {
        await WaterCodeActivity.removeExpired(at: AppClock.now)
        checkWaterShown()
        scheduleClassIsland()
        guard mode == .signedIn, hasStarted else { return }
        let oldest = min(balance.updatedAt ?? .distantPast, trades.value?.until ?? .distantPast)
        if AppClock.now.timeIntervalSince(oldest) > 300 { await refreshMoney() }
        // 应用一直没被关掉时，课表也要隔几个小时对一次，学校可能调了课。
        if AppClock.now.timeIntervalSince(timetable.updatedAt ?? .distantPast) > 6 * 3600 { await refreshTimetable() }
        if sports.value?.isDue(at: AppClock.now) != false { await refreshSportsQuietly(asked: false) }
    }

    /// 上次没读到的，回到应用或打开“我的”时再读一遍，不用把应用划掉重开。
    func rereadFailed() async {
        guard mode == .signedIn, hasStarted, Date.now.timeIntervalSince(failuresReadAt) > 60 else { return }
        let hasFailed = [timetable.error, exams.error, balance.error, services.error, trades.error].map { $0 != nil }
        guard hasFailed.contains(true) else { return }
        failuresReadAt = .now
        async let money: Void = hasFailed[2] || hasFailed[4] ? refreshMoney() : ()
        async let list: Void = hasFailed[3] ? refreshServices() : ()
        // 课表和考试共用教务登录，先后进行。
        if hasFailed[0] { await refreshTimetable() }
        if hasFailed[1] { await refreshExams() }
        _ = await (money, list)
    }

    func refreshBalance() async {
        let client = self.client
        await refresh(\.balance, cacheKey: .balance) { try await client.cardBalance() }
    }

    /// 卡里的钱可能在别处花过，打开充值和付款码时都重新读。别处正在读的话，等它读完就是新的。
    func rereadBalance() async {
        guard balance.isLoading else { return await refreshBalance() }
        while balance.isLoading, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(200)) }
    }

    /// 图表补齐更早的月份，不改变流水列表当前的筛选和翻页位置。
    func fillSpendingHistory() async {
        guard mode == .signedIn, !readingMonths else { return }
        let number = studentNumber
        readingMonths = true
        monthsError = nil
        defer { readingMonths = false }
        let now = AppClock.now
        spendingHistory = .load()
        let missing = spendingHistory.missing(at: now)
        var changed = false
        defer { if changed { reloadWidgets() } }
        do {
            for range in missing {
                try Task.checkCancellation()
                let list = try await readTrades(from: range.start, to: range.end)
                guard mode == .signedIn, studentNumber == number else { return }
                spendingHistory = .save(list, in: range, now: now)
                changed = true
            }
        } catch {
            if !Task.isCancelled, mode == .signedIn, studentNumber == number {
                monthsError = SchoolError.describe(error)
            }
        }
    }

    private func noteSpending(_ log: TradeLog) {
        guard let end = log.until else { return }
        spendingHistory = .save(log.trades, in: TradeRange(from: log.since, to: end), now: AppClock.now)
    }

    func refreshTrades(allowWebLogin: Bool = true) async {
        let log = await refresh(\.trades, cacheKey: .trades, onSuccess: noteSpending) { [self] in
            let end = AppClock.now, start = TradeLog.start(before: end)
            let list = if allowWebLogin {
                try await readTrades(from: start, to: end)
            } else {
                try await client.cardTrades(from: start, to: end)
            }
            return TradeLog(trades: list, since: start, until: end)
        }
        if let log, notifiesSpending {
            if let id = pendingSpendingID {
                pendingSpendingID = nil
                openedSpending = SpendingNoticeLog().find(id, account: studentNumber, in: log.trades)
            }
            await LowAlarm.shared.checkSpending(log, account: studentNumber)
        }
    }

    /// 接着往前读一段。
    func loadEarlierTrades() async {
        guard let log = trades.value, let end = SchoolCalendar.calendar.date(byAdding: .day, value: -1, to: log.since) else { return }
        await refresh(\.trades, cacheKey: .trades, onSuccess: noteSpending) { [self] in
            let start = TradeLog.start(before: end)
            return log.adding(try await readTrades(from: start, to: end), since: start)
        }
    }

    /// 只看一段日期。传空就回到全部。
    func showTrades(in range: TradeRange?) async {
        tradeRange = range
        rangedTrades = Loadable()
        await reloadTradeRange()
    }

    func reloadTradeRange() async {
        guard let range = tradeRange else { return }
        if let log = trades.value, mode == .demo || log.covers(range) {
            rangedTrades = Loadable(value: log.limited(to: range), updatedAt: log.until)
            return
        }
        guard mode == .signedIn else { return }
        guard range.dayCount <= TradeRange.longestDays else {
            rangedTrades.error = .unavailable("最多可查看一年，请缩短日期范围")
            return
        }
        rangedTrades.isLoading = true
        rangedTrades.error = nil
        do {
            var found: [CardTrade] = []
            for piece in range.pieces {
                found += try await readTrades(from: piece.start, to: piece.end)
                // 读的时候又换了日期，这次的结果就不要了。
                guard tradeRange == range else { return }
            }
            rangedTrades = Loadable(value: TradeLog(trades: found, since: range.start), updatedAt: AppClock.now)
        } catch {
            guard tradeRange == range else { return }
            rangedTrades.isLoading = false
            if !(error is CancellationError) {
                rangedTrades.error = error as? SchoolError ?? .unavailable(SchoolError.describe(error))
            }
        }
    }

    private func readTrades(from start: Date, to end: Date) async throws -> [CardTrade] {
        try await throughCard { try await self.client.cardTrades(from: start, to: end) }
    }

    /// 没能直接进入卡系统时，换网页登录，再做一次。进去以后才出的错不重试。
    private func throughCard<Value>(_ work: @MainActor () async throws -> Value) async throws -> Value {
        do {
            return try await work()
        } catch let error as SchoolError {
            guard case .unavailable = error, await client.cardPass == nil else { throw error }
            try await enterCardByWeb()
            return try await work()
        }
    }

    /// 借看不见的网页登录卡系统，再把登录状态拿回来。
    private func enterCardByWeb() async throws {
        await prepareWeb()
        let home = try await CardDoor().open()
        await client.absorb(await WebSession.pull())
        await client.adoptCardPass(home: home)
    }

    func refreshServices() async {
        let client = self.client
        await refresh(\.services, cacheKey: .services) { try await client.services() }
        // 第一次拿到服务列表时，挑几个常用的放到首页；之后由用户自己改。
        if defaults.stringArray(forKey: Preference.pinned) == nil, let list = services.value, mode == .signedIn {
            setPinned(DefaultPins.pick(from: list))
        }
    }

    func refreshExams() async {
        await refresh(\.exams, cacheKey: .exams) { [self] in
            await prepareWeb()
            do {
                return try await ExamReader().read(now: AppClock.now)
            } catch let error as SchoolError {
                // 没网时再来一遍也没用，别的都先续上登录再读一次。
                if case .network = error { throw error }
                guard await client.forceRenewal() else { throw error }
                await prepareWeb()
                return try await ExamReader().read(now: AppClock.now)
            }
        }
        scheduleExamAlarms()
    }

    // MARK: 考试提醒

    /// 第一次打开应用就问能不能发通知，系统只会弹一次。演示和自动截图时不问，免得挡住页面。
    func askForNotices() async {
        guard remindsExams || notifiesLow || notifiesSpending, !defaults.bool(forKey: Preference.demo), defaults.string(forKey: Preference.demoNow) == nil,
              await ExamAlarm.permission() == .unknown else { return }
        if await ExamAlarm.ask() == .allowed { scheduleExamAlarms() }
    }

    func setRemindsExams(_ isOn: Bool) {
        remindsExams = isOn
        defaults.set(isOn, forKey: Preference.remindsExams)
        scheduleExamAlarms()
    }

    func setExamReminders(_ reminders: [ExamReminder]) {
        examReminders = reminders.sorted()
        defaults.set(examReminders.map(\.minutes), forKey: Preference.examReminders)
        scheduleExamAlarms()
    }

    /// 考试安排、设置或登录状态变了，就把系统里的提醒重排一遍。
    private func scheduleExamAlarms() {
        let earlier = alarms
        alarms = Task {
            await earlier?.value
            guard mode == .signedIn, remindsExams else { return await ExamAlarm.schedule([]) }
            guard let board = exams.value else { return }
            let alerts = ExamReminder.alerts(for: board.exams, examReminders, now: .now)
            // 第一次打开时关着提醒、后来才打开的，在这里补问。
            if !alerts.isEmpty, await ExamAlarm.permission() == .unknown { _ = await ExamAlarm.ask() }
            await ExamAlarm.schedule(alerts)
        }
    }

    // MARK: 体育打卡

    /// 先用上次的凭据直接读，过期了再借看不见的网页登录一次。
    func refreshSports(byWeb: Bool = true, asked: Bool = true) async {
        // 正在不重新登录地悄悄读，等它读完再决定，不然人点的这次刷新就白点了。
        while byWeb, sports.isLoading, readsSportsQuickly { try? await Task.sleep(for: .milliseconds(300)) }
        await refresh(\.sports, cacheKey: .sports) { [self] in
            readsSportsQuickly = !byWeb
            sportsAttempt = SportsAttempt(at: .now)
            defer { keepSportsAttempt() }
            do {
                let count = try await readSports(byWeb: byWeb, asked: byWeb && asked)
                sportsAttempt?.isDone = true
                return count
            } catch {
                sportsAttempt?.problem = error is CancellationError ? "本次未重新登录" : SchoolError.describe(error)
                throw error
            }
        }
    }

    private func readSports(byWeb: Bool, asked: Bool) async throws -> SportsCount {
        // 应用自己登录过 WebVPN 以后，才能马上看出在不在校园网里。
        var canTellRoute = false
        if let pass = store.loadSports() {
            let reader = SportsReader(transport: URLSessionTransport(timeout: 12))
            do {
                let count = try await reader.count(with: pass, required: sports.value?.required, now: AppClock.now)
                sportsAttempt?.mark("沿用上次登录，读取成功")
                if byWeb, pass.isExamined != true { learnSports() }
                return count
            } catch {
                sportsAttempt?.mark("沿用上次登录，读取失败：\(SchoolError.describe(error))")
                if (error as? SchoolError) == .network(SchoolError.offline) { throw error }
                // 用户自己点的刷新不受“先歇一会儿”的限制。
                if asked || pass.canRenew(at: .now) {
                    if let count = await renewSports(pass) { return count }
                    canTellRoute = true
                }
            }
        } else {
            sportsAttempt?.mark("没有已保存的登录")
        }
        guard byWeb else { throw CancellationError() }

        // 登录体育平台要跳好几个网站，第一遍常常差一步，接着再走一遍就通了。所以自己多试几遍，不用人再点。
        let start = Date.now
        var hasRenewed = false
        for round in 1... {
            sportsEnteredAt = .now
            await prepareWeb()
            do {
                return try await enterSports(canTellRoute ? await client.sportsRoute() : .tunnel)
            } catch let error as SchoolError {
                canTellRoute = true
                sportsAttempt?.mark("第 \(round) 次失败：\(error.message)")
                if case .needLogin = error {
                    guard !hasRenewed, await client.forceRenewal() else { throw error }
                    hasRenewed = true
                }
                guard round < 3, Date.now.timeIntervalSince(start) < 50 else { throw error }
            }
        }
        throw CancellationError()
    }

    /// 不经过网页重新登录，几秒就好。登不上就回到网页那条路。
    private func renewSports(_ pass: SportsPass) async -> SportsCount? {
        do {
            let found = try await client.renewSports(pass, required: sports.value?.required) { step in
                Task { @MainActor [weak self] in self?.sportsAttempt?.mark(step) }
            }
            store.saveSports(found.pass)
            sportsAttempt?.mark("已在后台重新登录")
            return found.count
        } catch {
            sportsAttempt?.mark("后台重新登录失败：\(SchoolError.describe(error))")
            if case SchoolError.network = error { return nil }
            store.saveSports(pass.paused(at: .now))
            return nil
        }
    }

    /// 上次登录时还不会记令牌的来处，趁应用开着再用网页登录一遍，以后小组件就能自己登录。每次打开应用最多试一回。
    private func learnSports() {
        guard !hasTriedLearningSports else { return }
        hasTriedLearningSports = true
        Task { [self] in
            try? await Task.sleep(for: .seconds(2))
            guard mode == .signedIn, !sports.isLoading else { return }
            sportsAttempt = SportsAttempt(at: .now)
            sportsAttempt?.mark("通过网页登录，以记录登录方式")
            await prepareWeb()
            do {
                _ = try await enterSports(await client.sportsRoute())
                sportsAttempt?.isDone = true
            } catch { sportsAttempt?.problem = SchoolError.describe(error) }
            keepSportsAttempt()
        }
    }

    private func enterSports(_ route: SportsRoute) async throws -> SportsCount {
        let recording = await currentRecording()
        let door = SportsDoor(route: route) { [weak self] step in
            self?.sportsAttempt?.mark(step)
            recording?.note("体育打卡登录", step)
        }
        defer { recording?.note("体育打卡走过的网址", door.trail) }
        let found = try await door.read(
            entry: SportsPlatform.entry(in: services.value ?? []), verify: await client.session?.verify, studentNumber: studentNumber, now: AppClock.now
        )
        var pass = found.pass
        if let old = store.loadSports() {
            pass.recipe = pass.recipe ?? old.recipe
            pass.entry = pass.entry ?? old.entry
        }
        // 直接连校内地址时网页没登录 WebVPN，用应用自己登录的那份，出了校园网也接得上。
        if pass.cookie.isEmpty { pass.cookie = await client.cookieHeader(for: pass.base) }
        store.saveSports(pass)
        return found.count
    }

    private func keepSportsAttempt() {
        guard mode == .signedIn, let attempt = sportsAttempt else { return }
        var history = sportsHistory
        history.add(attempt)
        cache.save(history, .sportsHistory, at: .now)
        sportsAttempt = nil
    }

    /// 最近几次读打卡次数的经过，给诊断用。
    var sportsHistory: SportsHistory {
        mode == .demo ? .sample : cache.load(.sportsHistory, as: SportsHistory.self)?.value ?? SportsHistory()
    }

    /// 首页的卡片用。用户自己下拉或点刷新时一定去读；打开应用时凭据还能用就直接读，借网页登录十分钟最多一次。
    private func refreshSportsQuietly(asked: Bool) async {
        guard mode == .signedIn else { return }
        await refreshSports(byWeb: asked || Date.now.timeIntervalSince(sportsEnteredAt) > 600, asked: asked)
    }

    /// 小组件的刷新按钮。这时应用在后台，走不了网页登录，登录过期时不用网页自己重新登录。
    func refreshSportsFromWidget() async { await refreshSports(byWeb: false) }

    // MARK: 付款码和充值

    func payCode() async throws -> PayCode {
        guard mode == .signedIn else {
            return PayCode(id: "demo", image: PayCodeImage.sample("i大工 演示付款码，不能付款"))
        }
        await restoreSession()
        return try await reading { try await self.throughCard { try await self.client.payCode() } }
    }

    /// 问一次有没有被刷。没问到就当还没有，下一次再问。
    func outcome(of code: PayCode) async -> PayOutcome? {
        guard mode == .signedIn else { return nil }
        return try? await client.outcome(of: code)
    }

    func rechargeDesk(_ kind: RechargeKind) async throws -> RechargeDesk {
        guard mode == .signedIn else {
            if defaults.bool(forKey: Preference.startClosed) { throw SchoolError.closed(ClosedNotice(reason: "不在缴费期间", hours: "01:00 至 23:50")) }
            var desk = RechargeDesk.sample(kind)
            if defaults.bool(forKey: Preference.startWayIcons) {
                desk.ways = [.campusCard, .ccb, .wechat, .alipay]
                desk.icons = SchoolImages.samples(for: desk.ways)
            }
            return desk
        }
        await restoreSession()
        return try await reading {
            try await self.throughCard { try await self.client.desk(kind) }
        }
    }

    /// 重新读这个校区的网费余额，或者剩余电量和电表。
    func filled(_ desk: RechargeDesk) async throws -> RechargeDesk {
        var desk = desk
        guard mode == .signedIn, let campus = desk.campus else { return desk }
        if desk.kind == .electricity {
            guard let meter = try await reading({ try await self.throughCard { try await self.client.electricMeter(of: desk.holder, in: campus) } }) else {
                throw SchoolError.unavailable("该校区未查到你的宿舍")
            }
            desk.fill(meter)
        } else {
            desk.balance = try await reading { try await self.throughCard { try await self.client.networkBalance(of: desk.holder, in: campus) } }
        }
        return desk
    }

    /// 上次读到的是哪个校区。
    func knownCampus(_ kind: RechargeKind) -> String? {
        switch kind {
        case .card: nil
        case .network: network.value?.campus
        case .electricity: electricity.value?.campus
        }
    }

    /// 只开单，不付款。开单失败不自动重来，免得多开。
    func openRecharge(_ amount: String, by way: PayWay, at desk: RechargeDesk) async throws -> RechargeOrder {
        if desk.kind == .card { return try await client.openRecharge(amount, by: way, for: desk.holder) }
        // 单子里要带着充之前的余额。顺便确认登录还有效，扣玉兰卡的请求只能发一次。
        let desk = try await filled(desk)
        return desk.kind == .network ? try await client.openNetworkRecharge(amount, by: way, at: desk) : try await client.openElectricRecharge(amount, by: way, at: desk)
    }

    func result(of order: RechargeOrder) async -> RechargeResult {
        guard mode == .signedIn else { return .pending(nil) }
        return (try? await client.result(of: order)) ?? .pending(nil)
    }

    func cardRoute(_ title: String, _ page: SchoolLinks.CardPage) -> WebRoute? {
        guard mode == .signedIn else {
            notice = "演示模式不支持打开网页，请先登录"
            return nil
        }
        return WebRoute(title: title, url: SchoolLinks.cardHome, cardPage: page)
    }

    func paymentRoute(_ title: String, page: String) -> WebRoute { WebRoute(title: title, url: SchoolClient.rechargePage, page: page) }

    @discardableResult
    private func refresh<Value: Codable>(
        _ path: ReferenceWritableKeyPath<AppModel, Loadable<Value>>, cacheKey: LocalCache.Key,
        onSuccess: ((Value) -> Void)? = nil,
        load: @MainActor () async throws -> Value
    ) async -> Value? {
        guard mode == .signedIn, !self[keyPath: path].isLoading else { return nil }
        let account = studentNumber
        self[keyPath: path].isLoading = true
        self[keyPath: path].error = nil
        do {
            let value = try await reading(load)
            // 等待期间可能已经退出或切换账号，这时丢弃结果。
            guard mode == .signedIn, account == studentNumber else { return nil }
            let now = AppClock.now
            self[keyPath: path] = Loadable(value: value, updatedAt: now)
            cache.save(value, cacheKey, at: now)
            onSuccess?(value)
            publish()
            return value
        } catch {
            guard mode == .signedIn, account == studentNumber else { return nil }
            self[keyPath: path].isLoading = false
            if !(error is CancellationError) {
                self[keyPath: path].error = error as? SchoolError ?? .unavailable(SchoolError.describe(error))
            }
            return nil
        }
    }

    /// 读的时候说登录过期，就从头登录一次再读，还是不行才报错。只用来读，不用来扣钱。
    private func reading<Value>(_ load: @MainActor () async throws -> Value) async throws -> Value {
        let before = await client.session?.signedInAt
        do { return try await load() } catch let error as SchoolError {
            guard case .needLogin = error, try await client.startOver(since: before) else { throw error }
            return try await load()
        }
    }

    /// 真的要人重新输密码：有内容因为登录过期没读到，应用又没法自己登录（没存密码、密码改了、学校要验证码）。
    var needsSignIn: Bool {
        guard mode == .signedIn else { return false }
        let isExpired = [timetable.error, exams.error, balance.error, services.error, trades.error].contains {
            if case .needLogin = $0 { return true }
            return false
        }
        return isExpired && !canSignInAgain
    }

    // MARK: 常用服务

    /// 玉兰卡的子页面不一定单列在学校的服务目录里。
    var serviceList: [SchoolService] {
        let list = services.value ?? []
        return list.contains(where: \.isBathQuery) ? list : list + [.baths]
    }

    var pinnedServices: [SchoolService] {
        let all = serviceList
        return pinned.compactMap { id in all.first { $0.id == id } }
    }

    static let pinLimit = 8

    func togglePin(_ service: SchoolService) {
        if pinned.contains(service.id) {
            setPinned(pinned.filter { $0 != service.id })
        } else if pinned.count >= Self.pinLimit {
            notice = "首页最多显示 \(Self.pinLimit) 个，请先移出一个"
        } else {
            setPinned(pinned + [service.id])
        }
    }

    func movePins(from source: IndexSet, to destination: Int) {
        var ids = pinnedServices.map(\.id)
        ids.move(fromOffsets: source, toOffset: destination)
        setPinned(ids)
    }

    private func setPinned(_ ids: [String]) {
        pinned = ids
        if mode == .signedIn { defaults.set(ids, forKey: Preference.pinned) }
    }

    // MARK: 浴室空位

    func readBathReport(areaID: String?, room: String, campus: String?) async throws -> BathReport {
        if mode == .demo { return try DemoData.bathReport(areaID: areaID, room: room, campus: campus, now: AppClock.now) }
        guard mode == .signedIn else { throw SchoolError.needLogin("请先登录") }
        await restoreSession()
        return try await reading {
            try await throughCard {
                do {
                    if let report = try await client.bathReport(areaID: areaID, room: room, campus: campus) { return report }
                } catch let error as SchoolError {
                    switch error {
                    case .unavailable, .refused:
                        guard await client.cardPass != nil else { throw error }
                    default: throw error
                    }
                }
                try Task.checkCancellation()
                guard mode == .signedIn else { throw CancellationError() }
                await prepareWeb()
                let pass = try await client.enterCard()
                try Task.checkCancellation()
                return try await BathPageReader.read(pass: pass, areaID: areaID, room: room, campus: campus)
            }
        }
    }

    // MARK: 用水码

    private func presentWaterCode(_ code: WaterCode) async throws {
        // 先显示用水码，查空位失败也不影响用水。
        try await WaterCodeActivity.show(code, bath: baths.forActivity)
        Task { await baths.refresh(in: self) }
    }

    /// 今天已经有码就直接显示，没有才去学校申请，免得浪费每天唯一的一次机会。返回这次是不是新申请的。
    @discardableResult
    func showWaterCode() async throws -> Bool {
        let now = AppClock.now
        await WaterCodeActivity.removeExpired(at: now)
        if let waterCode, waterCode.isValid(at: now) {
            try await presentWaterCode(waterCode)
            return false
        }
        switch mode {
        case .signedOut: throw SchoolError.needLogin("请先登录")
        case .demo:
            if let closed = bathroom.closedNotice(at: now) { throw SchoolError.unavailable(closed) }
            keep(DemoData.waterCode(now: now))
        case .signedIn:
            await restoreSession()
            waterCode = nil
            defer { Task { bathroom = await client.bathroom } }
            let result = try await throughCard { try await self.client.waterCode() }
            keep(result.code)
            try await presentWaterCode(result.code)
            return result.isNew
        }
        if let waterCode { try await presentWaterCode(waterCode) }
        return true
    }

    private func keep(_ code: WaterCode) {
        waterCode = code
        if mode == .signedIn { cache.save(code, .waterCode, at: AppClock.now) }
    }

    /// 小组件和控制中心的按钮用。没有界面可以弹提示，没成功就在按钮上写一会儿原因。
    func showWaterCodeFromWidget() async throws {
        do {
            try await showWaterCode()
            waterNotice = nil
            checkWaterShown()
            publish()
            await baths.refresh(in: self)
        } catch {
            waterNotice = WaterNotice(text: shortReason(), at: .now)
            publish()
            throw error
        }
    }

    /// 按钮上写着什么就做什么。
    func toggleWaterCodeFromWidget(closes: Bool) async throws {
        if closes { await endWaterCode() } else { try await showWaterCodeFromWidget() }
    }

    func endWaterCode() async {
        await WaterCodeActivity.end()
        checkWaterShown(isAsked: true)
    }

    /// 灵动岛上的码放上去、收掉、失效、被系统结束，只要知道了，应用和所有小组件都马上跟着变。
    /// 用户点了关闭时，就算记着的没变也刷新，小组件上的可能还是旧的。
    func checkWaterShown(isAsked: Bool = false) {
        isWaterShown = WaterCodeActivity.isShowing
        let until = WaterCodeActivity.shownUntil
        guard var saved = shared.load(), isAsked || saved.waterShownUntil != until else { return chaseWidgets() }
        // 到点失效的，小组件自己早就换好了。
        let isPast = !isAsked && until == nil && !saved.showsWater(at: .now)
        saved.waterShownUntil = until
        shared.save(saved)
        Task { await ClassIsland.keepWakeCalls() }
        guard !isPast else { return }
        ReloadLog().askedForWater()
        reloadWidgets()
        chaseWidgets()
    }

    /// 应用在后台醒来时，码可能已经在锁屏上被划掉，或者被系统收掉了。
    func checkWaterInBackground() async {
        await WaterCodeActivity.removeExpired(at: AppClock.now)
        checkWaterShown()
        if isWaterShown { await baths.refresh(in: self) }
    }

    /// 应用在后台时，系统有时会漏掉更新小组件的请求。隔几秒看一眼，还写着旧状态的就再叫一次。
    private func chaseWidgets() {
        chase?.cancel()
        chase = Task {
            guard await !lateWidgets().isEmpty else { return }
            let ticket = UIApplication.shared.beginBackgroundTask { [weak self] in self?.chase?.cancel() }
            defer { UIApplication.shared.endBackgroundTask(ticket) }
            for wait in [3, 5, 8] {
                do { try await Task.sleep(for: .seconds(wait)) } catch { return }
                let late = await lateWidgets()
                guard !late.isEmpty, !Task.isCancelled else { return }
                ReloadLog().askedForWater()
                ReloadLog().askedByPerson()
                late.forEach { WidgetCenter.shared.reloadTimelines(ofKind: $0) }
                ControlCenter.shared.reloadControls(ofKind: WidgetKind.waterControl)
            }
        }
    }

    /// 放着的小组件里，用水码按钮还没跟上的那几种。
    private func lateWidgets() async -> Set<String> {
        let placed: [(kind: String, name: String)] = await withCheckedContinuation { answer in
            WidgetCenter.shared.getCurrentConfigurations { result in
                answer.resume(returning: ((try? result.get()) ?? []).map { ($0.kind, ReloadLog.waterName($0.kind, "\($0.family)")) })
            }
        }
        let until = shared.load()?.waterShownUntil, log = ReloadLog()
        return Set(placed.filter { [WidgetKind.balance, WidgetKind.water, WidgetKind.dashboard].contains($0.kind) && !log.hasDrawn(until, on: $0.name) }.map(\.kind))
    }

    private func shortReason() -> String {
        if mode == .signedOut { return "请先登录" }
        if bathroom.closedNotice(at: AppClock.now) != nil { return "\(bathroom.opensAt) 开放" }
        return WaterCodeActivity.isEnabled ? "申请失败" : "实时活动已关"
    }

    /// 只看今天有没有码，不申请，也不动灵动岛。读不到就算了，按钮还在。
    func checkWaterCode() async {
        guard mode == .signedIn, !isFetchingWaterCode else { return }
        isFetchingWaterCode = true
        defer { isFetchingWaterCode = false }
        let found = try? await throughCard { try await self.client.todaysWaterCode() }
        guard mode == .signedIn else { return }
        bathroom = await client.bathroom
        if let found, found.isValid(at: AppClock.now) { keep(found) }
    }

    /// 应用里的按钮用，也是写着什么就做什么。
    func toggleWaterCode() async {
        if isWaterShown { await endWaterCode() } else { await requestWaterCode() }
    }

    /// 应用里的按钮用：结果和错误都用一句提示说明。
    func requestWaterCode() async {
        guard !isFetchingWaterCode else { return }
        isFetchingWaterCode = true
        defer { isFetchingWaterCode = false }
        do {
            let isNew = try await showWaterCode()
            notice = isNew ? "申请成功，已显示在灵动岛和锁屏" : "已显示在灵动岛和锁屏"
            // 学校到点就停水，快到时间时提醒一下。
            if let minutes = waterCode?.minutesLeft(at: AppClock.now), minutes <= 20 { notice = "已显示在灵动岛，\(minutes) 分钟后停水" }
        } catch { notice = SchoolError.describe(error) }
        checkWaterShown()
    }

    // MARK: 快速进入

    /// 从小组件和灵动岛点进来。
    func follow(_ url: URL) {
        switch AppLink(url) {
        case .timetable: run(.timetable)
        case .card: run(.card)
        case .payCode: run(.payCode)
        case .sports: run(.sports)
        case .network: run(.traffic)
        case .recharge: run(.recharge)
        case .networkFee: run(.network)
        case .electricity: run(.power)
        case .electricityFee: run(.electricity)
        // 已经在岛上时是点灵动岛进来的，看一眼就行；不在岛上才放上去。
        case .waterCode: run(WaterCodeActivity.isShowing ? .card : .waterCode)
        // 付完款回来。充值页还开着就由它自己查结果，应用被系统关过的话去看余额。
        case nil: if PaymentApp.isReturn(url), sheet == nil, buttonSheet == nil, web == nil { run(.card) }
        }
    }

    func run(_ action: AppAction) {
        guard mode != .signedOut else { return }
        func show(_ page: HomePage) { (tab, homePath) = (.home, [page]) }
        if let sheet = action.sheet { return present(sheet) }
        switch action {
        case .timetable: tab = .timetable
        case .card: show(.card)
        case .baths: show(.baths)
        case .exams: show(.exams)
        case .sports: show(.sports)
        case .grades: openPage("成绩", SchoolLinks.gradeSheet, agent: .desktop)
        case .map: openPage("校园地图", SchoolLinks.campusMap)
        case .traffic: show(.network)
        case .power: show(.electricity)
        case .waterCode:
            show(.card)
            Task { await requestWaterCode() }
        case .payCode, .recharge, .network, .electricity: break
        }
    }

    /// 按钮自己弹的弹窗开着时，最外层弹不出别的，要等它先收起来。
    private func present(_ next: AppSheet) {
        guard let buttonSheet else { return sheet = next }
        guard next != buttonSheet else { return }
        self.buttonSheet = nil
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            sheet = next
        }
    }

    /// 从通知或长按图标的菜单点进来。
    func run(_ id: String) {
        if id.hasPrefix(SpendingNotice.prefix) {
            guard mode == .signedIn, notifiesSpending, SpendingNoticeLog().contains(id) else { return }
            let alreadyOpen = tab == .home && homePath.last == .card
            tradeRange = nil
            rangedTrades = Loadable()
            run(.card)
            openedSpending = SpendingNoticeLog().find(id, account: studentNumber, in: trades.value?.trades ?? [])
            // 小组件可能比应用先看到这笔消费。进入玉兰卡时会自动读一次最新流水。
            pendingSpendingID = openedSpending == nil ? id : nil
            if alreadyOpen, pendingSpendingID != nil { Task { await refreshTrades() } }
            return
        }
        guard mode != .signedOut, let action = availableQuickActions.first(where: { $0.id == id }) else { return }
        switch action.target {
        case .app(let action): run(action)
        case .service(let service): open(service)
        }
    }

    var availableQuickActions: [QuickAction] {
        AppAction.allCases.map { QuickAction(target: .app($0)) } + (services.value ?? []).map { QuickAction(target: .service($0)) }
    }

    func actions(in place: ActionPlace) -> [QuickAction] {
        let all = availableQuickActions
        return ids(in: place).compactMap { id in all.first { $0.id == id } }
    }

    func toggle(_ action: QuickAction, in place: ActionPlace) {
        let ids = ids(in: place)
        if ids.contains(action.id) {
            setActions(ids.filter { $0 != action.id }, in: place)
        } else if let limit = place.limit, actions(in: place).count >= limit {
            notice = "菜单最多显示 \(limit) 个，请先移出一个"
        } else {
            setActions(ids + [action.id], in: place)
        }
    }

    func moveActions(in place: ActionPlace, from source: IndexSet, to destination: Int) {
        var shown = actions(in: place).map(\.id)
        let hidden = ids(in: place).filter { !shown.contains($0) }
        shown.move(fromOffsets: source, toOffset: destination)
        // 学校暂时没给的服务不显示，但留在后面，等它回来。
        setActions(shown + hidden, in: place)
    }

    private func ids(in place: ActionPlace) -> [String] { actionIDs[place] ?? place.usual }

    private func setActions(_ ids: [String], in place: ActionPlace) {
        actionIDs[place] = ids
        if mode == .signedIn { defaults.set(ids, forKey: place.key) }
        if place == .icon { updateIconMenu() }
    }

    private func updateIconMenu() {
        UIApplication.shared.shortcutItems = mode == .signedOut ? [] : actions(in: .icon).map { action in
            UIApplicationShortcutItem(
                type: action.id, localizedTitle: action.title, localizedSubtitle: nil,
                icon: UIApplicationShortcutIcon(systemImageName: action.symbol)
            )
        }
    }

    /// 电费是后来加的。以前排过首页的人，替他把卡片和按钮各补上一次。
    private func addElectricityOnce() {
        guard !defaults.bool(forKey: Preference.addedElectricity) else { return }
        defaults.set(true, forKey: Preference.addedElectricity)
        if defaults.stringArray(forKey: Preference.homeCards) != nil {
            homeCards = HomeCard.adding(.electricity, after: .network, to: homeCards)
            defaults.set(homeCards.map(\.rawValue), forKey: Preference.homeCards)
        }
        if var ids = defaults.stringArray(forKey: Preference.homeActions) {
            let new = QuickAction.id(of: AppAction.electricity)
            guard !ids.contains(new) else { return }
            ids.insert(new, at: ids.firstIndex(of: QuickAction.id(of: AppAction.network)).map { $0 + 1 } ?? ids.count)
            defaults.set(ids, forKey: Preference.homeActions)
            actionIDs[.home] = ids
        }
    }

    // MARK: 首页的卡片

    func toggle(_ card: HomeCard) {
        setHomeCards(homeCards.contains(card) ? homeCards.filter { $0 != card } : homeCards + [card])
    }

    func moveHomeCards(from source: IndexSet, to destination: Int) {
        var cards = homeCards
        cards.move(fromOffsets: source, toOffset: destination)
        setHomeCards(cards)
    }

    private func setHomeCards(_ cards: [HomeCard]) {
        homeCards = cards
        if mode == .signedIn { defaults.set(cards.map(\.rawValue), forKey: Preference.homeCards) }
    }

    // MARK: 打开网页

    func open(_ service: SchoolService) {
        if service.isBathQuery { return run(.baths) }
        guard mode == .signedIn else {
            notice = "演示模式不支持打开网页，请先登录"
            return
        }
        guard service.canOpen else {
            notice = "“\(service.name)”没有可打开的网页"
            return
        }
        web = WebRoute(title: service.name, url: service.url, service: service)
    }

    func openPage(_ title: String, _ url: String, agent: WebAgent = .campus) {
        guard mode == .signedIn else {
            notice = "演示模式不支持打开网页，请先登录"
            return
        }
        web = WebRoute(title: title, url: url, agent: agent)
    }

    // MARK: 录制网页

    /// 体育平台读不到次数时，把打开它的过程录下来，看看卡在哪一步。
    func recordSports() async {
        guard mode == .signedIn else { return }
        let entry = SportsPlatform.entry(in: services.value ?? [])?.signedURL(verify: await client.session?.verify)
        web = WebRoute(title: "录制中", url: entry.map(SportsPlatform.tunneled) ?? SportsPlatform.runPage, recorder: await recorder())
    }

    /// 录一次玉兰卡里的操作，照着它做原生界面。
    func recordCard() async {
        guard mode == .signedIn else {
            notice = "请先登录"
            return
        }
        web = WebRoute(title: "录制中", url: SchoolLinks.cardHome, recorder: await recorder())
    }

    func recordBaths() async {
        guard mode == .signedIn else { notice = "请先登录"; return }
        stopRecordingPages()
        let trace = PageRecorder(secrets: await traceSecrets(), bathOnly: true)
        web = WebRoute(title: "录制浴室查询", url: SchoolLinks.cardHome, cardPage: .baths, recorder: trace)
        notice = "请等列表出现，切换一次区域，再点“结束记录”"
    }

    /// 录一次网络自助，看看流量和网费从哪里读。
    func recordNetworkHelp() async {
        guard mode == .signedIn else {
            notice = "请先登录"
            return
        }
        web = WebRoute(title: "录制中", url: SchoolLinks.networkHelp, recorder: await recorder())
    }

    private func recorder() async -> PageRecorder {
        stopRecordingPages()
        return PageRecorder(secrets: await traceSecrets())
    }

    /// 姓名、学号和登录凭据都要先抹掉再存。
    private func traceSecrets() async -> [String] {
        let session = await client.session
        let secrets = [name, studentNumber, session?.name, session?.studentNumber, session?.skey, session?.verify, session?.renewToken, session?.userID]
        return secrets.compactMap { $0 } + (session?.ticketItems.compactMap { $0["value"].string } ?? [])
    }

    /// 从网页的菜单里打开，一直记到用户自己结束。中间退出网页、重新打开应用都接着记在同一份里。
    func startRecordingPages() async -> PageRecorder {
        let recorder = PageRecorder(secrets: await traceSecrets(), isBrief: true)
        pageRecording = recorder
        isRecordingPages = true
        defaults.set(true, forKey: Preference.recordsPages)
        return recorder
    }

    func stopRecordingPages() {
        pageRecording?.stop()
        pageRecording = nil
        isRecordingPages = false
        defaults.removeObject(forKey: Preference.recordsPages)
    }

    /// 打开网页时要用的记录，没在记录时为空。付款的页面不记。
    func recording(for route: WebRoute, at address: String) async -> PageRecorder? {
        if let recorder = route.recorder { return recorder }
        guard route.page == nil, let recorder = await currentRecording() else { return nil }
        recorder.note("打开网页", "\(route.title)\n\(address)\n\(await loginAge())")
        return recorder
    }

    private func currentRecording() async -> PageRecorder? {
        guard isRecordingPages else { return nil }
        let secrets = await traceSecrets()
        if let pageRecording {
            pageRecording.hide(secrets)
            return pageRecording
        }
        let recorder = PageRecorder(secrets: secrets, isBrief: true, continues: true)
        pageRecording = recorder
        return recorder
    }

    private func loginAge() async -> String {
        guard let session = await client.session else { return "没有登录" }
        func age(_ date: Date?) -> String { date.map { "\(Int(Date.now.timeIntervalSince($0) / 60)) 分钟前" } ?? "不知道" }
        return "登录：\(age(session.signedInAt))，票据：\(age(session.ticketsSavedAt))，令牌：\(age(session.skeySavedAt))"
    }

    /// 网页加载前调用：续期登录状态，再交给网页。
    func prepareWeb() async {
        await client.prepareForWeb()
        let login = await client.session?.stamp
        if WebSession.isStale(for: login) {
            await client.dropWebLeftovers()
            WebSession.reset()
        }
        await WebSession.push(await client.webCookies(), for: login)
    }

    /// 回到应用时先把登录状态续好，打开网页就不用等。
    func renewLoginIfNeeded() async {
        guard mode == .signedIn, isRestored else { return }
        await client.prepareForWeb()
    }

    /// 网页停在了登录页：换一份新的登录状态给它。返回接下来该打开的地址，换不到时为空。
    func renewLogin(of web: WKWebView, for route: WebRoute, byPassword: Bool) async -> String? {
        if mode == .demo { return route.page == nil ? nil : route.url }
        guard mode == .signedIn else { return nil }
        let isRenewed = byPassword ? await client.signInAgain() : await client.forceRenewal()
        guard isRenewed, let session = await client.session else { return nil }
        await client.dropWebLeftovers()
        await WebSession.refill(web, with: await client.webCookies(), for: session.stamp)
        return route.service?.signedURL(verify: session.verify) ?? route.url
    }

    /// 有没有存着密码，登录过期时能自己重新登录。
    var canSignInAgain: Bool { mode == .demo || SchoolClient.canSignInAgain(store, at: .now) }

    /// 准备好登录状态，返回真正要打开的地址。
    func address(for route: WebRoute) async -> String {
        await prepareWeb()
        guard let service = route.service else { return route.url }
        return service.signedURL(verify: await client.session?.verify)
    }

    /// 网页关闭后调用：网页里新产生的登录状态给原生请求接着用。
    func finishWeb(_ web: WKWebView) async {
        // 并排浏览时可以从主栏退出账号，旧页不能把登录状态写回新会话。
        guard web.configuration.websiteDataStore === WebSession.store else { return }
        let cookies = await WebSession.pull(from: web)
        guard web.configuration.websiteDataStore === WebSession.store else { return }
        await client.absorb(cookies)
    }
}
