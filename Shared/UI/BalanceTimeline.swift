import WidgetKit

struct BalanceEntry: TimelineEntry {
    var date: Date
    var balance: CardBalance?
    var readAt: Date?
    var spending: DaySpending?
    var waterNotice: String?
    /// 手机还锁着，只画占位。
    var isLocked = false
}

/// 桌面和锁屏的余额小组件共用。
struct BalanceTimeline: TimelineProvider {
    /// 锁屏的小组件带“数据保护”权限，手机锁着时系统会用占位代替内容。
    var hidesWhenLocked = false

    func placeholder(in context: Context) -> BalanceEntry {
        hidesWhenLocked ? BalanceEntry(date: .now, isLocked: true) : sample
    }

    func getSnapshot(in context: Context, completion: @escaping (BalanceEntry) -> Void) {
        let entry = entry(SharedStore().load())
        completion(entry.balance == nil && context.isPreview ? sample : entry)
    }

    /// 半小时后请系统再来要一次。零点也换一次，昨天的支出不能留到今天。
    func getTimeline(in context: Context, completion: @escaping (Timeline<BalanceEntry>) -> Void) {
        Task {
            let snapshot = await BalanceFeed.shared.latest(), now = Date.now
            let changes = [WaterCode.endOfDay(now), snapshot?.waterNotice?.endsAt].compactMap { $0 }.filter { $0 > now }
            let dates = [now] + changes.sorted()
            completion(Timeline(entries: dates.map { entry(snapshot, at: $0) }, policy: .after(now + WidgetSnapshot.refreshInterval)))
        }
    }

    private var sample: BalanceEntry {
        BalanceEntry(date: .now, balance: SampleData.balance, readAt: .now, spending: SampleData.spending(now: .now))
    }

    private func entry(_ snapshot: WidgetSnapshot?, at date: Date = .now) -> BalanceEntry {
        BalanceEntry(
            date: date, balance: snapshot?.balance, readAt: snapshot?.balanceReadAt, spending: snapshot?.spending,
            waterNotice: snapshot?.waterNotice?.text(at: date)
        )
    }
}
