import Foundation

/// 演示模式和小组件预览用的示例。全部是编的，不对应任何真实的课程安排或余额。
enum SampleData {
    static let balance = CardBalance(amount: "128.60", reportedAt: nil)
    static func spending(now: Date) -> DaySpending { DaySpending(cents: 2130, readAt: now) }
    static func sports(now: Date) -> SportsCount { SportsCount(done: 19, runs: 13, clubs: 4, contests: 2, readAt: now) }
    static func network(now: Date) -> NetworkFee { NetworkFee(amount: "36.50", campus: "N001", readAt: now) }
    /// 用得不快不慢，和月份走到的位置差不多。
    static func usage(now: Date) -> NetworkUsage {
        let calendar = SchoolCalendar.calendar
        let weights = [0.7, 1.2, 0.8, 1.5, 0.9, 0.6, 1.3]
        let day = calendar.component(.day, from: now) - 1
        let fraction = now.timeIntervalSince(calendar.startOfDay(for: now)) / 86400
        let complete = Double(day / 7 * 7) + weights.prefix(day % 7).reduce(0, +)
        let gb = (complete + fraction * weights[day % 7]) * 3.5
        return NetworkUsage(used: gb * 1024, balance: "36.50", readAt: now)
    }

    static func traffic(now: Date) -> [TrafficReading] {
        let calendar = SchoolCalendar.calendar, today = calendar.startOfDay(for: now)
        let dates = (-14...0).compactMap { calendar.date(byAdding: .day, value: $0, to: today) } + [now]
        return dates.map { TrafficReading(at: $0, used: usage(now: $0).usedGB, quota: 150) }
    }

    static func electricity(now: Date) -> Electricity { Electricity(left: "64.80", campus: "E002", room: "示例楼 3 层 312", readAt: now) }
    /// 最近几天每天用掉的电，最后一个是今天到现在用的。
    static func readings(now: Date) -> [PowerReading] {
        let uses = [5.1, 6.4, 4.2, 7.8, 5.5, 3.1, 6.0, 2.4], today = SchoolCalendar.calendar.startOfDay(for: now)
        var left = 64.8 + uses.reduce(0, +)
        return uses.indices.map { index in
            defer { left -= uses[index] }
            return PowerReading(at: SchoolCalendar.calendar.date(byAdding: .day, value: index - uses.count + 1, to: today) ?? now, left: left)
        } + [PowerReading(at: now, left: 64.8)]
    }
    static let week = 17

    static func timetable(now: Date) -> Timetable {
        let early = Array(1...16), all = Array(1...18), late = Array(9...18)
        let odd = all.filter { $0 % 2 == 1 }, even = all.filter { $0 % 2 == 0 }
        func course(_ name: String, _ day: Int, _ start: Int, _ end: Int, _ room: String, _ teacher: String, _ weeks: [Int]) -> CourseMeeting {
            CourseMeeting(name: name, weekday: day, startUnit: start, endUnit: end, room: room, teachers: teacher, weeks: weeks)
        }
        return Timetable(
            semesterName: "演示学期",
            meetings: [
                course("工科数学分析", 1, 1, 2, "示例楼 A201", "林老师", all),
                course("大学物理", 1, 3, 4, "示例楼 B105", "周老师", all),
                course("工程图学", 1, 5, 6, "示例楼 C312", "顾老师", all),
                course("大学英语", 2, 1, 2, "示例楼 A408", "许老师", all),
                course("线性代数", 2, 3, 4, "示例楼 A203", "沈老师", all),
                course("大学物理实验", 2, 5, 7, "实验楼 306", "周老师", odd),
                course("程序设计基础", 2, 9, 10, "机房 402", "韩老师", all),
                course("工科数学分析", 3, 1, 2, "示例楼 A201", "林老师", all),
                course("工程力学", 3, 3, 4, "示例楼 B207", "陆老师", late),
                course("体育", 3, 7, 8, "体育馆", "贺老师", early),
                course("大学物理", 4, 1, 2, "示例楼 B105", "周老师", all),
                course("批判性阅读与写作", 4, 5, 6, "示例楼 D110", "许老师", all),
                course("程序设计实验", 4, 7, 8, "机房 402", "韩老师", even),
                course("线性代数", 5, 1, 2, "示例楼 A203", "沈老师", odd),
                course("工程图学", 5, 3, 4, "示例楼 C312", "顾老师", all),
                course("工程力学", 5, 5, 6, "示例楼 B207", "陆老师", late)
            ],
            slots: TimeSlot.standard,
            firstMonday: SchoolCalendar.firstMonday(currentWeek: week, now: now)
        )
    }
}

extension RechargeDesk {
    static func sample(_ kind: RechargeKind) -> RechargeDesk {
        var desk = RechargeDesk(kind: kind, holder: "")
        if kind == .network {
            desk.campuses = [Campus(id: "N001", name: "凌水主校区"), Campus(id: "N002", name: "开发区校区"), Campus(id: "N003", name: "盘锦校区")]
            (desk.campus, desk.balance) = ("N001", "36.50")
        }
        if kind == .electricity {
            desk.campuses = [Campus(id: "E002", name: "凌水主校区"), Campus(id: "E001", name: "开发区校区"), Campus(id: "E003", name: "盘锦校区")]
            (desk.campus, desk.balance, desk.room) = ("E002", "64.80", "示例楼 3 层 312")
        }
        return desk
    }
}
