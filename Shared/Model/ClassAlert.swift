import Foundation

/// 还没上课、正在上课、刚下课。
enum ClassPhase: Sendable { case before, during, over }

/// 哪节课什么时候上灵动岛、什么时候收掉。
struct ClassAlert: Codable, Hashable, Identifiable, Sendable {
    var name: String
    var room: String?
    var teachers: String?
    var start: Date
    var end: Date
    /// 上岛的时间。
    var showsAt: Date

    /// 下课后再留一分钟才收掉。
    var closesAt: Date { end + 60 }
    /// 上课时叫醒应用一次，好约下课的时间；下课后再叫醒一次来收。系统常常晚十几秒，所以收的那次早一点叫，醒早了就等一等。
    var wakesAt: [Date] { [start, closesAt - 20] }

    /// 上岛时就已经上课了，不用等着从橙色换成蓝色。
    var beginsAtOnce: Bool { start.timeIntervalSince(showsAt) < 1 }

    /// 换了教室或时间就算另一条，好把旧的换掉。
    var id: String { "\(name)|\(room ?? "")|\(Int(start.timeIntervalSince1970))|\(Int(end.timeIntervalSince1970))" }

    /// 用来试效果的假课：上岛两分钟后上课，上两分半。约给系统的时间最早在两分钟以后，上课和下课都不能更短。
    static func trial(at now: Date) -> ClassAlert {
        ClassAlert(name: trialName, room: "示例楼 A203", start: now + 128, end: now + 278, showsAt: now + 8)
    }

    private static let trialName = "灵动岛测试"
    var isTrial: Bool { name.hasPrefix(Self.trialName) }

    /// 提前几分钟上岛，可以选这几种。
    static let choices = [5, 10, 15, 20, 30, 45, 60]
    static let usual = 15

    /// 接下来的几节课，按时间排好。上一节还没下课就等它下课再上岛，免得两节挤在一起。
    static func upcoming(in table: Timetable, minutesBefore: Int, now: Date, days: Int = 7) -> [ClassAlert] {
        var result: [ClassAlert] = []
        for offset in 0..<days {
            guard let day = SchoolCalendar.calendar.date(byAdding: .day, value: offset, to: now) else { continue }
            var last = Date.distantPast
            for session in table.sessions(on: day).sorted(by: { ($0.start, $0.end) < ($1.start, $1.end) }) {
                let early = session.start - Double(minutesBefore) * 60
                let showsAt = min(session.start, max(early, last))
                last = max(last, session.end)
                guard session.end > now else { continue }
                result.append(ClassAlert(name: session.meeting.name, room: session.meeting.room, teachers: session.meeting.teachers,
                                         start: session.start, end: session.end, showsAt: showsAt))
            }
        }
        return result
    }
}
