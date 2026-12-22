import Foundation

/// 玉兰卡的一笔流水。
struct CardTrade: Codable, Equatable, Sendable {
    var merchant: String
    /// 单位是分，支出为负。
    var cents: Int
    var date: Date
    /// 学校给的类型，例如“持卡人消费”。
    var kind: String?
    /// 刷卡机把这笔传给学校的时间，常比交易晚一些。
    var uploadedAt: Date?

    var isIncome: Bool { cents > 0 }

    static func parse(_ list: JSON) -> [CardTrade] {
        (list.array ?? []).compactMap { item in
            guard let amount = item["txamt"].string.flatMap(cents), let date = item["txdate"].string.flatMap(formatter.date) else { return nil }
            let kind = item["txname"].string
            return CardTrade(
                merchant: item["mername"].string ?? kind ?? "玉兰卡", cents: amount, date: date, kind: kind,
                uploadedAt: item["update"].string.flatMap(formatter.date)
            )
        }
        .sorted { $0.date > $1.date }
    }

    static func cents(_ text: String) -> Int? {
        guard let value = Decimal(string: text.replacingOccurrences(of: ",", with: ""), locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        return NSDecimalNumber(decimal: value * 100).intValue
    }

    /// 例如 -12.50、+100.00。
    var amountText: String { (isIncome ? "+" : cents < 0 ? "-" : "") + Money.yuan(cents) }

    /// 例如“2026年12月23日 周三 07:42:10”。
    var fullTime: String { Self.fullTime(date) }

    static func fullTime(_ date: Date) -> String {
        let year = SchoolCalendar.calendar.component(.year, from: date)
        let day = "\(year)年\(SchoolCalendar.monthDay(date)) \(SchoolCalendar.weekdayName(SchoolCalendar.weekday(of: date)))"
        return day + " " + formatter.string(from: date).suffix(8)
    }

    static func dayText(_ date: Date) -> String { String(formatter.string(from: date).prefix(10)) }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = SchoolCalendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()
}

/// 已经读到的流水和它覆盖的日期。
struct TradeLog: Codable, Equatable, Sendable {
    /// 学校一次最多给 31 天。
    static let span = 30

    var trades: [CardTrade] = []
    var since: Date
    /// 最近一次读到哪一刻。往前翻更早的流水不算。
    var until: Date?

    struct Day: Identifiable, Equatable {
        var date: Date
        var trades: [CardTrade]
        var id: Date { date }
        var spent: Int { TradeLog.spent(trades) }
    }

    var days: [Day] {
        let groups = Dictionary(grouping: trades) { SchoolCalendar.calendar.startOfDay(for: $0.date) }
        return groups.map { Day(date: $0.key, trades: $0.value.sorted { $0.date > $1.date }) }.sorted { $0.date > $1.date }
    }

    static func spent(_ trades: [CardTrade]) -> Int { -trades.filter { $0.cents < 0 }.reduce(0) { $0 + $1.cents } }

    /// 这个月到现在花了多少。
    func spentThisMonth(now: Date) -> Int {
        let calendar = SchoolCalendar.calendar
        return Self.spent(trades.filter { calendar.isDate($0.date, equalTo: now, toGranularity: .month) })
    }

    /// 读取那天的支出。
    var spending: DaySpending? {
        until.map { until in
            DaySpending(cents: Self.spent(trades.filter { SchoolCalendar.days(from: $0.date, to: until) == 0 }), readAt: until)
        }
    }

    /// 手里的流水够不够回答这段日期。
    func covers(_ range: TradeRange) -> Bool {
        guard let until else { return false }
        return range.start >= SchoolCalendar.calendar.startOfDay(for: since) && SchoolCalendar.days(from: until, to: range.end) <= 0
    }

    func limited(to range: TradeRange) -> TradeLog {
        TradeLog(trades: trades.filter { range.contains($0.date) }, since: range.start, until: until)
    }

    static func start(before end: Date) -> Date {
        SchoolCalendar.calendar.date(byAdding: .day, value: -span, to: SchoolCalendar.calendar.startOfDay(for: end)) ?? end
    }

    /// 往前接一段更早的流水。
    func adding(_ older: [CardTrade], since: Date) -> TradeLog {
        TradeLog(trades: trades + older.filter { $0.date < self.since }, since: since, until: until)
    }
}
