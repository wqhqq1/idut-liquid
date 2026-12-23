import Foundation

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
    /// 系统叫醒应用常常要晚十几秒，所以早一点叫，醒早了就等一等。
    var wakesAt: Date { closesAt - 20 }

    /// 换了教室或时间就算另一条，好把旧的换掉。
    var id: String { "\(name)|\(room ?? "")|\(Int(start.timeIntervalSince1970))|\(Int(end.timeIntervalSince1970))" }

    /// 用来试效果的假课。系统最早在上岛两分钟后才认下课，所以不能更短。
    static func trial(at now: Date) -> ClassAlert {
        ClassAlert(name: trialName, room: "示例楼 A203", start: now + 40, end: now + 130, showsAt: now + 8)
    }

    private static let trialName = "试一下上岛"
    var isTrial: Bool { name == Self.trialName }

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
