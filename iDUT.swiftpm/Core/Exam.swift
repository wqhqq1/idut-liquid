import Foundation

struct Exam: Codable, Hashable, Identifiable, Sendable {
    var courseName: String
    /// 学校给的原始时间文本，解析不出来时直接显示它。
    var timeText: String
    var place: String?
    var seat: String?
    var kind: String?
    var status: String?
    var remark: String?
    var start: Date?
    var end: Date?

    var id: String { "\(courseName)|\(timeText)|\(place ?? "")|\(seat ?? "")" }

    func isFinished(at now: Date) -> Bool {
        guard let last = end ?? start?.addingTimeInterval(2 * 3600) else { return false }
        return last < now
    }

    /// 距离开考还有几天；没有时间或已经开考返回 nil。
    func daysLeft(from now: Date) -> Int? {
        guard let start, start > now else { return nil }
        return SchoolCalendar.days(from: now, to: start)
    }
}

struct ExamBoard: Codable, Equatable, Sendable {
    var semesterName: String?
    var exams: [Exam]

    func upcoming(at now: Date) -> [Exam] {
        exams.filter { !$0.isFinished(at: now) }
            .sorted { ($0.start ?? .distantFuture) < ($1.start ?? .distantFuture) }
    }

    func finished(at now: Date) -> [Exam] {
        exams.filter { $0.isFinished(at: now) }
            .sorted { ($0.start ?? .distantPast) > ($1.start ?? .distantPast) }
    }
}

/// 考试页面脚本返回值的解析，以及考试时间文本的识别。
/// 移植自 my-dut（GPL-3.0）的 data/AcademicReader.kt 和 notification/ExamTimeParser.kt。
enum ExamParser {
    enum PageState {
        case ready(ExamBoard)
        case needLogin
        /// 还没加载完；有些情况要再跳到带学生编号的页面。
        case waiting(next: String?)
    }

    static func state(from script: String?, now: Date = Date()) -> PageState {
        guard let script, let payload = JSON(text: script), payload.object != nil else { return .waiting(next: nil) }
        if payload["needLogin"].bool == true { return .needLogin }
        guard payload["ready"].bool == true else { return .waiting(next: payload["nextUrl"].string) }
        return .ready(board(payload, now: now))
    }

    static func board(_ payload: JSON, now: Date) -> ExamBoard {
        let semester = payload["selectedSemester"].string ?? payload["semesters"].array?.first?.string
        if let list = payload["exams"].array {
            return ExamBoard(semesterName: semester, exams: list.map { item in
                exam(
                    name: item["courseName"].string, time: item["examTime"].string, place: item["place"].string,
                    seat: item["seat"].string, kind: item["type"].string, status: item["status"].string,
                    remark: item["remark"].string, now: now
                )
            })
        }
        var exams: [Exam] = []
        for table in payload["tables"].array ?? [] {
            let headers = (table["headers"].array ?? []).map { $0.string ?? "" }
            for row in table["rows"].array ?? [] {
                let cells = (row.array ?? []).map { $0.string ?? "" }
                func cell(_ keys: String...) -> String? {
                    for key in keys {
                        if let index = headers.firstIndex(where: { $0.contains(key) }), cells.indices.contains(index),
                           !cells[index].isEmpty { return cells[index] }
                    }
                    return nil
                }
                guard let name = cell("课程名称", "科目名称", "课程") ?? cells.first, !name.isEmpty else { continue }
                exams.append(exam(
                    name: name, time: cell("时间"), place: cell("地点", "考场"), seat: cell("座位"),
                    kind: cell("类型", "方式"), status: cell("状态"), remark: cell("备注"), now: now
                ))
            }
        }
        return ExamBoard(semesterName: semester, exams: exams)
    }

    private static func exam(
        name: String?, time: String?, place: String?, seat: String?, kind: String?, status: String?, remark: String?, now: Date
    ) -> Exam {
        let range = time.flatMap { timeRange($0, now: now) }
        return Exam(
            courseName: name ?? "未知课程", timeText: time ?? "时间待定", place: place, seat: seat,
            kind: kind, status: status, remark: remark, start: range?.start, end: range?.end
        )
    }

    /// 识别“2026-12-28 09:00~11:00”“12月28日 9:00-11:00”等写法。
    static func timeRange(_ raw: String, now: Date) -> (start: Date, end: Date?)? {
        let text = raw
            .replacingOccurrences(of: "：", with: ":")
            .replacingOccurrences(of: "－", with: "-")
            .replacingOccurrences(of: "—", with: "-")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
        guard let day = day(text, now: now) else { return nil }

        func at(_ hour: String, _ minute: String) -> Date? {
            guard let hour = Int(hour), let minute = Int(minute), (0...23).contains(hour), (0...59).contains(minute)
            else { return nil }
            return SchoolCalendar.calendar.date(byAdding: .minute, value: hour * 60 + minute, to: day)
        }
        let span = TimetableParser.groups(#"(\d{1,2})\s*:\s*(\d{2})(?::\d{2})?\s*[-~～至到]\s*(?:\d{4}-\d{1,2}-\d{1,2}\s+)?(\d{1,2})\s*:\s*(\d{2})"#, in: text).first
        if let span, let start = at(span[1], span[2]) { return (start, at(span[3], span[4])) }
        guard let single = TimetableParser.groups(#"(\d{1,2})\s*:\s*(\d{2})"#, in: text).first,
              let start = at(single[1], single[2]) else { return nil }
        return (start, nil)
    }

    private static func day(_ text: String, now: Date) -> Date? {
        func make(_ year: Int, _ month: String, _ day: String) -> Date? {
            guard let month = Int(month), let day = Int(day), (1...12).contains(month), (1...31).contains(day) else { return nil }
            return SchoolCalendar.calendar.date(from: DateComponents(year: year, month: month, day: day))
        }
        if let full = TimetableParser.groups(#"(\d{4})\s*[年./-]\s*(\d{1,2})\s*[月./-]\s*(\d{1,2})"#, in: text).first,
           let year = Int(full[1]) { return make(year, full[2], full[3]) }
        guard let short = TimetableParser.groups(#"(\d{1,2})\s*月\s*(\d{1,2})\s*日"#, in: text).first
                ?? TimetableParser.groups(#"(?<!\d)(\d{1,2})-(\d{1,2})(?![\d:])"#, in: text).first else { return nil }
        // 没写年份时取离今天最近的那一年，跨年的期末考试不会算错。
        let year = SchoolCalendar.calendar.component(.year, from: now)
        return [year, year + 1, year - 1]
            .compactMap { make($0, short[1], short[2]) }
            .min { abs($0.timeIntervalSince(now)) < abs($1.timeIntervalSince(now)) }
    }
}
