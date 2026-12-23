import Foundation

/// 用户自己加的一门课，一门课可以有几个时段。
struct OwnCourse: Codable, Hashable, Identifiable, Sendable {
    struct Time: Codable, Hashable, Identifiable, Sendable {
        var id = UUID()
        /// 1 是周一，7 是周日。
        var weekday: Int
        var startUnit: Int
        var endUnit: Int
        var room = ""
    }

    var id = UUID()
    var name = ""
    var teachers = ""
    var weeks: [Int]
    var times: [Time]
    /// 在哪个学期加的。换了学期就不再显示。
    var semesterName: String?

    var isReady: Bool { !name.trimmed.isEmpty && !weeks.isEmpty && !times.isEmpty }

    /// 变成和学校课表一样的时段。
    var meetings: [CourseMeeting] {
        times.map { time in
            CourseMeeting(
                name: name.trimmed, weekday: time.weekday, startUnit: min(time.startUnit, time.endUnit), endUnit: max(time.startUnit, time.endUnit),
                room: time.room.trimmed.isEmpty ? nil : time.room.trimmed, teachers: teachers.trimmed.isEmpty ? nil : teachers.trimmed,
                weeks: weeks.sorted(), ownID: id
            )
        }
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

extension Timetable {
    /// 学校的课表加上自己加的课。
    func adding(_ courses: [OwnCourse]) -> Timetable {
        var table = self
        table.meetings += courses.filter { $0.semesterName == semesterName }.flatMap(\.meetings)
        return table
    }

    /// 和它撞时间的课，自己不算。
    func clashes(with course: OwnCourse) -> [CourseMeeting] {
        let weeks = Set(course.weeks)
        return meetings.filter { other in
            other.ownID != course.id && !weeks.isDisjoint(with: other.weeks) && course.meetings.contains {
                $0.weekday == other.weekday && $0.startUnit <= other.endUnit && other.startUnit <= $0.endUnit
            }
        }
    }

    /// 一节课在格子里的位置。同一时间有几门课时并排放，不互相盖住。
    struct Lane: Identifiable, Hashable {
        var meeting: CourseMeeting
        var index: Int
        var count: Int
        var id: String { meeting.id }
    }

    func lanes(inWeek week: Int) -> [Lane] {
        var result: [Lane] = []
        for (_, day) in Dictionary(grouping: meetings(inWeek: week), by: \.weekday) {
            // 按开始时间排，连在一起重叠的算一组，组里各占一条。
            var group: [Lane] = [], groupEnd = 0
            func close() {
                let count = (group.map(\.index).max() ?? 0) + 1
                result += group.map { Lane(meeting: $0.meeting, index: $0.index, count: count) }
                group = []
            }
            for meeting in day.sorted(by: { ($0.startUnit, $0.endUnit, $0.id) < ($1.startUnit, $1.endUnit, $1.id) }) {
                if meeting.startUnit > groupEnd { close(); groupEnd = 0 }
                let busy = Set(group.filter { $0.meeting.endUnit >= meeting.startUnit }.map(\.index))
                let free = (0...group.count).first { !busy.contains($0) } ?? group.count
                group.append(Lane(meeting: meeting, index: free, count: 1))
                groupEnd = max(groupEnd, meeting.endUnit)
            }
            close()
        }
        return result.sorted { ($0.meeting.weekday, $0.meeting.startUnit, $0.index) < ($1.meeting.weekday, $1.meeting.startUnit, $1.index) }
    }
}
