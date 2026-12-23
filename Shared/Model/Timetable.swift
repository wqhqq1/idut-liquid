import Foundation

struct TimeSlot: Codable, Hashable, Sendable {
    var index: Int
    /// 从零点算起的分钟数。
    var start: Int
    var end: Int

    static func clock(_ minutes: Int) -> String {
        String(format: "%d:%02d", minutes / 60, minutes % 60)
    }

    var startText: String { Self.clock(start) }
    var endText: String { Self.clock(end) }

    /// 学校作息表的默认值，接口没给时使用。
    static let standard: [TimeSlot] = [
        (800, 845), (850, 935), (1005, 1050), (1055, 1140),
        (1330, 1415), (1420, 1505), (1535, 1620), (1625, 1710),
        (1800, 1845), (1850, 1935), (1940, 2025), (2030, 2115)
    ].enumerated().map { TimeSlot(index: $0.offset + 1, hhmm: $0.element.0, $0.element.1) }

    init(index: Int, start: Int, end: Int) {
        self.index = index
        self.start = start
        self.end = end
    }

    init(index: Int, hhmm start: Int, _ end: Int) {
        self.init(index: index, start: start / 100 * 60 + start % 100, end: end / 100 * 60 + end % 100)
    }
}

/// 一门课在一周里的一个时段。
struct CourseMeeting: Codable, Hashable, Identifiable, Sendable {
    var name: String
    /// 1 是周一，7 是周日。
    var weekday: Int
    var startUnit: Int
    var endUnit: Int
    var room: String?
    var teachers: String?
    var weeks: [Int]
    /// 自己加的课才有，用来找回原来那条去改。
    var ownID: UUID?

    var id: String {
        (ownID.map { "\($0)|" } ?? "") + "\(name)|\(weekday)|\(startUnit)|\(endUnit)|\(room ?? "")|\(teachers ?? "")|\(weeks.first ?? 0)-\(weeks.last ?? 0)-\(weeks.count)"
    }

    func isHeld(inWeek week: Int) -> Bool { weeks.contains(week) }

    /// 例如“1-8、10 周”。
    var weeksText: String {
        let sorted = weeks.sorted()
        guard var start = sorted.first else { return "周次未公布" }
        var previous = start
        var parts: [String] = []
        for week in sorted.dropFirst() {
            if week == previous + 1 { previous = week; continue }
            parts.append(start == previous ? "\(start)" : "\(start)-\(previous)")
            start = week
            previous = week
        }
        parts.append(start == previous ? "\(start)" : "\(start)-\(previous)")
        return parts.joined(separator: "、") + " 周"
    }

    var unitsText: String {
        startUnit == endUnit ? "第 \(startUnit) 节" : "第 \(startUnit)-\(endUnit) 节"
    }
}

/// 落到具体日期上的一节课。
struct ClassSession: Hashable, Identifiable, Sendable {
    var meeting: CourseMeeting
    var start: Date
    var end: Date

    var id: String { "\(meeting.id)@\(Int(start.timeIntervalSince1970))" }
}

struct Timetable: Codable, Equatable, Sendable {
    var semesterName: String?
    var meetings: [CourseMeeting]
    var slots: [TimeSlot]
    /// 第 1 周的周一。用日期而不是“当前第几周”存，缓存放几天也不会错周。
    var firstMonday: Date?

    static let maxWeek = 30

    var weekCount: Int {
        let last = meetings.flatMap(\.weeks).max() ?? 0
        return min(max(last, 18), Self.maxWeek)
    }

    func week(on date: Date) -> Int? {
        guard let firstMonday else { return nil }
        let days = SchoolCalendar.days(from: firstMonday, to: date)
        guard days >= 0 else { return nil }
        let week = days / 7 + 1
        return week <= Self.maxWeek ? week : nil
    }

    func date(week: Int, weekday: Int) -> Date? {
        guard let firstMonday else { return nil }
        return SchoolCalendar.calendar.date(byAdding: .day, value: (week - 1) * 7 + weekday - 1, to: firstMonday)
    }

    func meetings(inWeek week: Int) -> [CourseMeeting] {
        meetings.filter { $0.isHeld(inWeek: week) }
            .sorted { ($0.weekday, $0.startUnit, $0.name) < ($1.weekday, $1.startUnit, $1.name) }
    }

    func slot(_ index: Int) -> TimeSlot? { slots.first { $0.index == index } }

    func timeText(for meeting: CourseMeeting) -> String {
        guard let start = slot(meeting.startUnit), let end = slot(meeting.endUnit) else { return meeting.unitsText }
        return "\(start.startText) – \(end.endText)"
    }

    func sessions(on date: Date) -> [ClassSession] {
        guard let week = week(on: date) else { return [] }
        let day = SchoolCalendar.calendar.startOfDay(for: date)
        let weekday = SchoolCalendar.weekday(of: date)
        return meetings(inWeek: week).filter { $0.weekday == weekday }.compactMap { meeting in
            guard let first = slot(meeting.startUnit), let last = slot(meeting.endUnit),
                  let start = SchoolCalendar.calendar.date(byAdding: .minute, value: first.start, to: day),
                  let end = SchoolCalendar.calendar.date(byAdding: .minute, value: last.end, to: day)
            else { return nil }
            return ClassSession(meeting: meeting, start: start, end: end)
        }
    }

    /// 正在上的课，或之后 `days` 天里最近的一节。
    func currentOrNext(after now: Date, within days: Int = 7) -> ClassSession? {
        for offset in 0..<days {
            guard let day = SchoolCalendar.calendar.date(byAdding: .day, value: offset, to: now) else { continue }
            if let hit = sessions(on: day).first(where: { $0.end > now }) { return hit }
        }
        return nil
    }
}

/// 学校在东八区，日期一律按北京时间算，出国时课表也不会错位。
enum SchoolCalendar {
    static let timeZone = TimeZone(identifier: "Asia/Shanghai") ?? TimeZone(secondsFromGMT: 8 * 3600)!

    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.locale = Locale(identifier: "zh_CN")
        calendar.firstWeekday = 2
        return calendar
    }()

    static func weekday(of date: Date) -> Int {
        (calendar.component(.weekday, from: date) + 5) % 7 + 1
    }

    static func days(from start: Date, to end: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: end)).day ?? 0
    }

    static func monday(of date: Date) -> Date {
        let day = calendar.startOfDay(for: date)
        return calendar.date(byAdding: .day, value: 1 - weekday(of: date), to: day) ?? day
    }

    /// 由“今天是第几周”反推第 1 周的周一。
    static func firstMonday(currentWeek: Int, now: Date) -> Date? {
        calendar.date(byAdding: .day, value: -(currentWeek - 1) * 7, to: monday(of: now))
    }

    static let weekdayNames = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]

    static func weekdayName(_ weekday: Int) -> String {
        weekdayNames.indices.contains(weekday - 1) ? weekdayNames[weekday - 1] : ""
    }

    static func monthDay(_ date: Date) -> String {
        let parts = calendar.dateComponents([.month, .day], from: date)
        return "\(parts.month ?? 0)月\(parts.day ?? 0)日"
    }

    static func time(_ date: Date) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    /// 今天、明天、后天，或“周三”“1月6日”。
    static func relativeDay(_ date: Date, now: Date) -> String {
        switch days(from: now, to: date) {
        case 0: "今天"
        case 1: "明天"
        case 2: "后天"
        case 3...6: weekdayName(weekday(of: date))
        default: monthDay(date)
        }
    }
}
