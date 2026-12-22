import Foundation

/// 小组件在哪些时刻需要换内容，以及那一刻该显示什么。
struct ScheduleMoment: Equatable, Sendable {
    var date: Date
    /// 今天还没结束的课，正在上的排第一。
    var today: [ClassSession]
    var tomorrow: [ClassSession]
    /// 今天没课时，之后最近的一节。
    var next: ClassSession?
    var week: Int?

    init(_ table: Timetable, at now: Date) {
        date = now
        today = table.sessions(on: now).filter { $0.end > now }
        let calendar = SchoolCalendar.calendar
        tomorrow = calendar.date(byAdding: .day, value: 1, to: now).map(table.sessions(on:)) ?? []
        next = table.currentOrNext(after: now)
        week = table.week(on: now)
    }

    var current: ClassSession? { today.first { $0.start <= date } }

    /// 从现在到后天零点之间，每次上课、下课和跨天都要更新一次。
    static func dates(for table: Timetable, from now: Date, days: Int = 2) -> [Date] {
        let calendar = SchoolCalendar.calendar
        let today = calendar.startOfDay(for: now)
        var result: Set<Date> = [now]
        for offset in 0..<days {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            if day > now { result.insert(day) }
            for session in table.sessions(on: day) { result.formUnion([session.start, session.end].filter { $0 > now }) }
        }
        return result.sorted()
    }
}
