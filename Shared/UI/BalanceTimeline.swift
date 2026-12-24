import AppIntents
import WidgetKit

struct BalanceEntry: TimelineEntry {
    var date: Date
    var balance: CardBalance?
    var readAt: Date?
    var spending: DaySpending?
    var network: NetworkFee?
    var electricity: Electricity?
    var limits: LowLimits?
    var waterNotice: String?
    var showsWater = false
    /// 数字盖着，点一下才显示。
    var isCovered = false
    var buttons = WidgetButton.usual
    var showsRecharge = true

    /// 带“数据保护”权限的那个，手机锁着时画的就是这一张，字由系统涂成色块。
    /// 里面不放示例金额，万一没遮住，也不会让人当成真的余额。
    static var blank: BalanceEntry { BalanceEntry(date: .now, balance: CardBalance(amount: "--.--")) }

    func with(_ options: BalanceOptions) -> BalanceEntry {
        var entry = self
        (entry.buttons, entry.showsRecharge) = (options.buttons, options.showsRecharge)
        return entry
    }
}

/// 桌面上的余额小组件，能自己选按钮。
struct BalanceOptionsTimeline: AppIntentTimelineProvider {
    private let base = BalanceTimeline()

    func placeholder(in context: Context) -> BalanceEntry { base.placeholder(in: context) }

    func snapshot(for configuration: BalanceOptions, in context: Context) async -> BalanceEntry {
        base.snapshot(isPreview: context.isPreview).with(configuration)
    }

    func timeline(for configuration: BalanceOptions, in context: Context) async -> Timeline<BalanceEntry> {
        let timeline = await base.timeline(for: context.family)
        return Timeline(entries: timeline.entries.map { $0.with(configuration) }, policy: timeline.policy)
    }
}

/// 桌面和锁屏的余额小组件共用。
struct BalanceTimeline: TimelineProvider {
    var place = BalancePlace.home

    func placeholder(in context: Context) -> BalanceEntry {
        switch place {
        case .home: sample
        case .lock: BalanceEntry(date: .now, isCovered: true)
        case .protected: .blank
        }
    }

    func getSnapshot(in context: Context, completion: @escaping (BalanceEntry) -> Void) {
        completion(snapshot(isPreview: context.isPreview))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BalanceEntry>) -> Void) {
        let family = context.family
        Task { completion(await timeline(for: family)) }
    }

    func snapshot(isPreview: Bool) -> BalanceEntry {
        let entry = entry(SharedStore().load())
        return entry.balance == nil && isPreview ? sample : entry
    }

    /// 到期后请系统再来要一次。零点也换一次，昨天的支出不能留到今天。
    func timeline(for family: WidgetFamily) async -> Timeline<BalanceEntry> {
        // 刚点了“显示”就先把已有的数字亮出来，收起以后再去读新的。
        let widget = "\(place.rawValue).\(family)"
        if place == .lock, let saved = SharedStore().load(), let end = saved.lockBalanceShownUntil, end > .now {
            // 收起时的那次更新是点出来的，不算自动。
            _ = ReloadLog().begin(.balance, widget: widget, next: .distantFuture)
            return Timeline(entries: [entry(saved), entry(saved, at: end)], policy: .atEnd)
        }
        let log = ReloadLog(), saved = SharedStore().load(), water = ReloadLog.waterName(WidgetKind.balance, "\(family)")
        // 用水码刚上岛或刚收掉，先把按钮换过来，数字晚几分钟再读。
        let isQuick = log.isForWater() || place == .home && !log.hasDrawn(saved?.waterShownUntil, on: water)
        let next = isQuick ? WidgetSnapshot.nextRefresh(after: .now, readAt: saved?.moneyReadAt) : WidgetSnapshot.nextRefresh(after: .now)
        let isAutomatic = log.begin(.balance, widget: widget, next: next)
        let snapshot = isQuick ? saved : await BalanceFeed.shared.latest(isAutomatic: isAutomatic), now = Date.now
        if place == .home { log.drew(snapshot?.waterShownUntil, on: water) }
        // 有人说排得很远的内容会拖住下一次更新，所以零点那次到晚上才排。
        let midnight = WaterCode.endOfDay(now)
        let changes = [midnight.timeIntervalSince(now) < 4 * 3600 ? midnight : nil, snapshot?.waterNotice?.endsAt, snapshot?.waterShownUntil].compactMap { $0 }.filter { $0 > now }
        let dates = [now] + changes.sorted()
        return Timeline(entries: dates.map { entry(snapshot, at: $0) }, policy: .after(isQuick ? next : WidgetSnapshot.nextRefresh(after: now)))
    }

    private var sample: BalanceEntry {
        BalanceEntry(date: .now, balance: SampleData.balance, readAt: .now, spending: SampleData.spending(now: .now), network: SampleData.network(now: .now), electricity: SampleData.electricity(now: .now))
    }

    private func entry(_ snapshot: WidgetSnapshot?, at date: Date = .now) -> BalanceEntry {
        BalanceEntry(
            date: date, balance: snapshot?.balance, readAt: snapshot?.balanceReadAt, spending: snapshot?.spending, network: snapshot?.network,
            electricity: snapshot?.electricity, limits: snapshot?.limits,
            waterNotice: snapshot?.waterNotice?.text(at: date), showsWater: snapshot?.showsWater(at: date) ?? false, isCovered: snapshot.map { place.covers($0, at: date) } ?? false
        )
    }
}
