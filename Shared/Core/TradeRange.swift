import Foundation

/// 筛选流水用的起止日期，两头都算在内。
struct TradeRange: Equatable, Sendable {
    static let longestDays = 366

    let start: Date
    let end: Date

    /// 起止填反了也没关系。
    init(from first: Date, to second: Date) {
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
        start == end ? Self.day(start, now: now) : "\(Self.day(start, now: now))至\(Self.day(end, now: now))"
    }

    private static func day(_ date: Date, now: Date) -> String {
        let calendar = SchoolCalendar.calendar, year = calendar.component(.year, from: date)
        return (year == calendar.component(.year, from: now) ? "" : "\(year)年") + SchoolCalendar.monthDay(date)
    }
}
