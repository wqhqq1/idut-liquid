import Foundation

/// 考试前多久提醒一次，单位是分钟。
struct ExamReminder: Codable, Hashable, Identifiable, Comparable, Sendable {
    var minutes: Int

    var id: Int { minutes }

    /// 默认提前一天和一小时。
    static let usual = [ExamReminder(minutes: 1440), ExamReminder(minutes: 60)]
    static let choices = [10080, 4320, 2880, 1440, 720, 180, 120, 60, 30, 15].map { ExamReminder(minutes: $0) }
    static let limit = 6
    static let longest = 30 * 1440

    static func < (left: ExamReminder, right: ExamReminder) -> Bool { left.minutes > right.minutes }

    /// 例如“1 天”“1 小时”“1 小时 30 分钟”。
    var length: String {
        let parts = [(minutes / 1440, "天"), (minutes % 1440 / 60, "小时"), (minutes % 60, "分钟")]
        return parts.filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }.joined(separator: " ")
    }

    var title: String { "提前 \(length)" }

    /// 一条排好的提醒。
    struct Alert: Equatable, Identifiable, Sendable {
        var id: String
        var at: Date
        var title: String
        var body: String
    }

    /// 系统最多替一个应用记 64 条，留几条余量。
    static let capacity = 60

    /// 把还没到的提醒排好，早的在前。时间待定的考试排不了。
    static func alerts(for exams: [Exam], _ reminders: [ExamReminder], now: Date) -> [Alert] {
        let all = exams.flatMap { exam -> [Alert] in
            guard let start = exam.start, start > now else { return [] }
            return Set(reminders).compactMap { reminder in
                let at = start.addingTimeInterval(-Double(reminder.minutes) * 60)
                guard at > now else { return nil }
                let day = SchoolCalendar.relativeDay(start, now: at)
                let place = [exam.place ?? "地点待定", exam.seat.map { "座位 \($0)" }].compactMap { $0 }.joined(separator: "，")
                return Alert(
                    id: "\(reminder.minutes)|\(exam.id)", at: at, title: "\(exam.courseName)考试",
                    body: "\(day) \(SchoolCalendar.time(start)) 开考，还有 \(reminder.length)。\(place)"
                )
            }
        }
        return Array(all.sorted { ($0.at, $0.id) < ($1.at, $1.id) }.prefix(capacity))
    }
}
