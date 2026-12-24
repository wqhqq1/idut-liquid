import Foundation

/// 小组件要显示的内容。只有课表、余额、当天支出的合计、网费余额、本月流量、剩余电量和体育打卡次数，不含用水码、姓名、学号和任何凭据。
struct WidgetSnapshot: Codable, Equatable, Sendable {
    var timetable: Timetable?
    var balance: CardBalance?
    var balanceReadAt: Date?
    var spending: DaySpending?
    var sports: SportsCount?
    var network: NetworkFee?
    var usage: NetworkUsage?
    var electricity: Electricity?
    var isDemo = false
    var waterNotice: WaterNotice?
    /// 用水码正放在灵动岛上，到这个时间失效。没在岛上时为空。只记时间，不记码。
    var waterShownUntil: Date?
    /// 在锁屏上点了“显示”，到这个时间再藏起来。
    var lockBalanceShownUntil: Date?
    /// 用户选了锁屏余额一直显示。
    var alwaysShowsLockBalance: Bool?
    /// 少到什么程度算不足，要不要发通知。
    var limits: LowLimits?
    var notifiesLow: Bool?

    /// 小组件的内容过了这么久就算旧了，请系统再来要一次。
    ///
    /// 系统一天大约只给七十次，要得太勤会提前用完，之后整天都不更新。所以白天二十分钟一次，夜里不要。
    static let refreshInterval: TimeInterval = 20 * 60
    static let quietHours = 0..<6

    /// 请系统最早什么时候再来。落在夜里就推到早上。
    static func nextRefresh(after now: Date) -> Date {
        let next = now + refreshInterval, calendar = SchoolCalendar.calendar
        guard quietHours.contains(calendar.component(.hour, from: next)) else { return next }
        return calendar.date(bySettingHour: quietHours.upperBound, minute: 0, second: 0, of: next) ?? next
    }

    /// 为了用水码先画了一次、没有联网读的，按上次读的时间接着来，最早也要过五分钟。
    static func nextRefresh(after now: Date, readAt: Date?) -> Date {
        let next = max(now + 5 * 60, (readAt ?? .distantPast) + refreshInterval), usual = nextRefresh(after: now)
        return quietHours.contains(SchoolCalendar.calendar.component(.hour, from: next)) ? usual : min(next, usual)
    }

    /// 余额和支出里较早读到的那个。
    var moneyReadAt: Date? { balanceReadAt.flatMap { date in spending.map { min(date, $0.readAt) } } }

    static let lockBalanceLasts: TimeInterval = 30

    /// 网费余额。优先用充值页面那边的数，那边读不到时用网络自助写的。
    var networkBalance: String? { network?.amount ?? usage?.balance }

    func showsWater(at now: Date) -> Bool { waterShownUntil.map { now < $0 } ?? false }

    func showsLockBalance(at now: Date) -> Bool {
        if alwaysShowsLockBalance == true { return true }
        guard let lockBalanceShownUntil else { return false }
        // 也防着时间被往回调，数字一直露着。
        return now < lockBalanceShownUntil && lockBalanceShownUntil.timeIntervalSince(now) <= Self.lockBalanceLasts
    }

    /// 该重新读了：内容过期了（留一分钟余量），或者已经是第二天。
    func isDue(at now: Date) -> Bool {
        guard let balanceReadAt, let spending else { return true }
        let oldest = min(balanceReadAt, spending.readAt)
        return now.timeIntervalSince(oldest) >= Self.refreshInterval - 60 || spending.amount(on: now) == nil
    }

    /// 小组件自己读到的可能比应用里缓存的新，写入时留下新的那份。
    func keepingNewer(from other: WidgetSnapshot) -> WidgetSnapshot {
        guard !isDemo, !other.isDemo else { return self }
        var merged = self
        // 锁屏时应用读不到自己的缓存，不能把小组件里的课表冲掉。
        if timetable == nil { merged.timetable = other.timetable }
        if let date = other.balanceReadAt, date > balanceReadAt ?? .distantPast { (merged.balance, merged.balanceReadAt) = (other.balance, date) }
        if let spending = other.spending, spending.readAt > self.spending?.readAt ?? .distantPast { merged.spending = spending }
        if let sports = other.sports, sports.readAt > self.sports?.readAt ?? .distantPast { merged.sports = sports }
        if let network = other.network, network.readAt > self.network?.readAt ?? .distantPast { merged.network = network }
        if let usage = other.usage, usage.readAt > self.usage?.readAt ?? .distantPast { merged.usage = usage }
        if let electricity = other.electricity, electricity.readAt > self.electricity?.readAt ?? .distantPast { merged.electricity = electricity }
        merged.lockBalanceShownUntil = other.lockBalanceShownUntil
        return merged
    }
}

/// 应用和小组件共用的一小块存储。
///
/// 自己签名安装时，签名工具可能会改共享容器的名字，所以不写死，而是从签名里找真正拿到的那个。
/// 有些签名会让几个应用共用同一个容器，所以文件名带上本应用的标识。
struct SharedStore: Sendable {
    static let groupID = "group.local.idut.liquid"

    private let file: URL?

    init(folder: URL? = SharedStore.container) {
        file = folder?.appendingPathComponent("local.idut.widget.json")
    }

    /// 签名不支持共享容器时为空，小组件会提示原因。
    var isAvailable: Bool { file != nil }

    func load() -> WidgetSnapshot? {
        guard let file, let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    /// 返回内容有没有变，没变就不用刷新小组件。
    @discardableResult
    func save(_ snapshot: WidgetSnapshot) -> Bool {
        guard let file, snapshot != load(), let data = try? JSONEncoder().encode(snapshot) else { return false }
        try? data.write(to: file, options: Self.writing)
        return true
    }

    #if os(iOS)
    /// 锁屏时小组件也要能读，所以只要求开机后解锁过一次。
    static let writing: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
    #else
    static let writing: Data.WritingOptions = .atomic
    #endif

    func clear() { if let file { try? FileManager.default.removeItem(at: file) } }

    #if os(iOS)
    /// 真正拿到的共享分组。钥匙串也用它，应用和小组件才能共用登录会话。
    static let group: String? = candidates.first {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil
    }
    static let container: URL? = group.flatMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }
    #else
    static let container: URL? = nil
    #endif

    private static var candidates: [String] {
        let renamed = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
        return pick(renamed + Provisioning.appGroups) + [groupID]
    }

    /// 应用和小组件要挑中同一个，所以排好序，名字里带本应用的优先。
    static func pick(_ groups: [String]) -> [String] {
        Set(groups).sorted { left, right in
            let ours = (left.contains("idut"), right.contains("idut"))
            return ours.0 == ours.1 ? left < right : ours.0
        }
    }
}

/// 安装包里的描述文件，记录了签名实际给了哪些权限。
enum Provisioning {
    static let entitlements = allowed(in: Bundle.main.bundleURL)

    private static func allowed(in bundle: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: bundle.appendingPathComponent("embedded.mobileprovision")) else { return nil }
        return parse(data)?["Entitlements"] as? [String: Any]
    }

    /// 真正写进签名里的权限。签名工具可能会丢掉描述文件不支持的权限，所以直接看可执行文件末尾的签名。
    static func signed(in executable: Data) -> [String: Any]? {
        guard let start = executable.range(of: Data([0xFA, 0xDE, 0x71, 0x71]), options: .backwards)?.lowerBound else { return nil }
        return parse(executable[start...])
    }

    /// 带“数据保护”的锁屏余额，锁着时系统会不会藏。看它那个扩展的签名，只用来写说明，不影响显示。
    static let protectsBalance: Bool = {
        let file = Bundle.main.bundleURL.pathExtension == "appex" ? Bundle.main.executableURL : protectedWidgets?.appendingPathComponent("iDUTProtectedWidgets")
        guard let file, let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return false }
        return signed(in: data)?[dataProtection] as? String == "NSFileProtectionComplete"
    }()

    /// 描述文件允不允许这项权限。允许却没签上，是签名工具漏掉了。
    static var allowsDataProtection: Bool { (protectedWidgets.flatMap(allowed) ?? entitlements)?[dataProtection] != nil }

    private static var protectedWidgets: URL? { Bundle.main.builtInPlugInsURL?.appendingPathComponent("iDUTProtectedWidgets.appex") }

    private static let dataProtection = "com.apple.developer.default-data-protection"

    static var appGroups: [String] { entitlements?["com.apple.security.application-groups"] as? [String] ?? [] }

    /// 描述文件是签过名的，中间夹着一段 plist。
    static func parse(_ data: Data) -> [String: Any]? {
        guard let start = data.range(of: Data("<plist".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex) else { return nil }
        return try? PropertyListSerialization.propertyList(from: data[start.lowerBound..<end.upperBound], format: nil) as? [String: Any]
    }
}
