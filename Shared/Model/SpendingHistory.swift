import Foundation

/// 按校历日保留支出合计，单位为分。已查询但没有消费记 0，没有查到的日期留空。
struct SpendingHistory: Equatable, Sendable {
    private var totals: [Date: Int] = [:]
    private static let calendar = SchoolCalendar.calendar
    static let monthCount = 12

    /// 按校历从最早的月份排到本月，本月只累计到今天。
    static func months(at now: Date) -> [DateInterval] {
        let calendar = Self.calendar
        guard let current = calendar.dateInterval(of: .month, for: now) else { return [] }
        return (0..<monthCount).reversed().compactMap { offset in
            calendar.date(byAdding: .month, value: -offset, to: current.start).flatMap { calendar.dateInterval(of: .month, for: $0) }
        }
    }

    /// 一次只请求一个自然月，月末最多 31 天。已读到的日期不必重复查。
    func missing(at now: Date) -> [TradeRange] {
        Self.months(at: now).reversed().compactMap { month in
            let days = Self.dates(in: month, through: now).filter { totals[$0] == nil }
            guard let first = days.first, let last = days.last else { return nil }
            return TradeRange(from: first, to: last)
        }
    }

    private static func dates(in month: DateInterval, through now: Date) -> [Date] {
        let end = min(now, month.end.addingTimeInterval(-1))
        return (0...SchoolCalendar.days(from: month.start, to: end)).compactMap {
            calendar.date(byAdding: .day, value: $0, to: month.start)
        }
    }

    mutating func record(_ trades: [CardTrade], in range: TradeRange) {
        let grouped = Dictionary(grouping: trades) { Self.calendar.startOfDay(for: $0.date) }
        for offset in 0..<range.dayCount {
            guard let day = Self.calendar.date(byAdding: .day, value: offset, to: range.start) else { continue }
            totals[day] = TradeLog.spent(grouped[day] ?? [])
        }
    }

    struct Year: Equatable, Sendable {
        let months: [DailyUse.Day]
        let totalCents: Int?

        var totalText: String { totalCents.map { "¥" + Money.yuan($0) } ?? "待补齐" }
    }

    /// 总额和柱图使用同一批流水，按分累加。缺少任意一天时先显示已读完整的月份。
    func year(at now: Date) -> Year {
        var total = 0
        let months = Self.months(at: now).map { month -> DailyUse.Day in
            let dates = Self.dates(in: month, through: now)
            let values = dates.compactMap { totals[$0] }
            guard values.count == dates.count else { return DailyUse.Day(date: month.start) }
            let cents = values.reduce(0, +)
            total += cents
            return DailyUse.Day(date: month.start, used: Double(cents) / 100)
        }
        let complete = months.count == Self.monthCount && months.allSatisfy { $0.used != nil }
        return Year(months: months, totalCents: complete ? total : nil)
    }

    func days(at now: Date, count: Int = 14) -> [DailyUse.Day] {
        DailyUse(now: now, count: count).days.map { day in
            DailyUse.Day(date: day.date, used: totals[day.date].map { Double($0) / 100 })
        }
    }

    static func demo(at now: Date) -> SpendingHistory {
        var history = SpendingHistory()
        let log = DemoData.trades(now: now)
        for month in months(at: now) {
            for date in dates(in: month, through: now) {
                let day = calendar.component(.day, from: date), monthNumber = calendar.component(.month, from: date)
                history.totals[date] = (day * 137 + monthNumber * 321) % 3700 + 200 * (monthNumber % 5)
            }
        }
        history.record(log.trades, in: TradeRange(from: log.since, to: now))
        return history
    }

    /// 不把商户和流水明细交给小组件。
    private struct Total: Codable {
        var day: Date
        var cents: Int
    }

    private static var file: ReadingFile<Total> {
        ReadingFile(file: ReadingFile<Total>.folder?.appendingPathComponent("local.idut.spending.json"))
    }

    static func load() -> SpendingHistory {
        var history = SpendingHistory()
        for item in file.load() { history.totals[item.day] = item.cents }
        return history
    }

    @discardableResult
    static func save(_ trades: [CardTrade], in range: TradeRange, now: Date) -> SpendingHistory {
        var history = load()
        history.record(trades, in: range)
        let start = months(at: now).first?.start ?? now
        history.totals = history.totals.filter { $0.key >= start && $0.key <= now }
        file.save(history.totals.map { Total(day: $0.key, cents: $0.value) })
        return history
    }

    static func clear() { file.clear() }
}
