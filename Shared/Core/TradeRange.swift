import Foundation

/// 常用时间段。一周从周一算起，还没过完的算到今天。
enum TradePeriod: CaseIterable, Sendable {
    case thisWeek, lastWeek, thisMonth, lastMonth, threeMonths, pastYear

    var title: String {
        switch self {
        case .thisWeek: "本周"
        case .lastWeek: "上周"
        case .thisMonth: "本月"
        case .lastMonth: "上月"
        case .threeMonths: "近三月"
        case .pastYear: "过去一年"
        }
    }

    func range(now: Date) -> TradeRange {
        let calendar = SchoolCalendar.calendar, monday = SchoolCalendar.monday(of: now)
        let month = calendar.dateInterval(of: .month, for: now)?.start ?? now
        func shift(_ date: Date, _ component: Calendar.Component, _ value: Int) -> Date {
            calendar.date(byAdding: component, value: value, to: date) ?? date
        }
        let (start, end) = switch self {
        case .thisWeek: (monday, now)
        case .lastWeek: (shift(monday, .day, -7), shift(monday, .day, -1))
        case .thisMonth: (month, now)
        case .lastMonth: (shift(month, .month, -1), shift(month, .day, -1))
        case .threeMonths: (shift(shift(now, .month, -3), .day, 1), now)
        // 起止两天都计入，从上一年同日的次日算到今天。
        case .pastYear: (shift(shift(now, .year, -1), .day, 1), now)
        }
        return TradeRange(from: start, to: end, period: self)
    }
}

/// 筛选流水用的起止日期，两头都算在内。
struct TradeRange: Equatable, Sendable {
    static let longestDays = 366

    let start: Date
    let end: Date
    /// 从常用时间段里选的才有，显示时用它的名字。
    let period: TradePeriod?

    /// 起止填反了也没关系。
    init(from first: Date, to second: Date, period: TradePeriod? = nil) {
        self.period = period
        let calendar = SchoolCalendar.calendar
        start = calendar.startOfDay(for: min(first, second))
        end = calendar.startOfDay(for: max(first, second))
    }

    var dayCount: Int { SchoolCalendar.days(from: start, to: end) + 1 }

    func contains(_ date: Date) -> Bool { date >= start && SchoolCalendar.days(from: date, to: end) >= 0 }

    /// 学校一次最多给 31 天，长的分几次读，新的在前。
    var pieces: [TradeRange] {
        var result: [TradeRange] = [], last = end
        while last >= start {
            let first = max(start, TradeLog.start(before: last))
            result.append(TradeRange(from: first, to: last))
            guard let next = SchoolCalendar.calendar.date(byAdding: .day, value: -1, to: first) else { break }
            last = next
        }
        return result
    }

    func title(now: Date) -> String {
        if let period { return period.title }
        return start == end ? Self.day(start, now: now) : "\(Self.day(start, now: now))至\(Self.day(end, now: now))"
    }

    private static func day(_ date: Date, now: Date) -> String {
        let calendar = SchoolCalendar.calendar, year = calendar.component(.year, from: date)
        return (year == calendar.component(.year, from: now) ? "" : "\(year)年") + SchoolCalendar.monthDay(date)
    }
}
