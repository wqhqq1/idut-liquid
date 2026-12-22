import Foundation

/// 教务系统课表的解析。移植自 my-dut（GPL-3.0）的 data/ScheduleRepository.kt。
enum TimetableParser {
    struct Page {
        var semesterID: String
        var semesterName: String
        var studentPersonID: String?
        var businessType: String
    }

    // MARK: 课表页

    static func page(_ html: String) -> Page? {
        guard let select = firstGroup(
            #"<select[^>]*id\s*=\s*["']?(?:allSemesters|semesters)["']?[^>]*>([\s\S]*?)</select>"#, in: html
        ) else { return nil }

        var semesters: [(id: String, name: String)] = []
        var selected: Int?
        for match in groups(#"<option([^>]*)>([\s\S]*?)</option>"#, in: select) {
            let name = plainText(match[2])
            guard !name.isEmpty else { continue }
            let id = firstGroup(#"value\s*=\s*["']?([^"'\s>]+)"#, in: match[1]) ?? name
            if id.lowercased() == "all" { continue }
            if firstGroup(#"\b(selected)\b"#, in: match[1]) != nil { selected = semesters.count }
            semesters.append((id, name))
        }
        guard !semesters.isEmpty else { return nil }

        // 下拉框没标出当前学期时，再看脚本里的 semesterId，最后退回第一项（通常是最新学期）。
        if selected == nil, let scripted = firstGroup(#"semesterId\s*[:=]\s*['"]?(\d+)"#, in: html) {
            selected = semesters.firstIndex { $0.id == scripted }
        }
        let semester = semesters[selected ?? 0]
        return Page(
            semesterID: semester.id,
            semesterName: semester.name,
            studentPersonID: firstGroup(#"stdPersonId['"]?\s*\]?\s*[:=]\s*['"]?(\d+)"#, in: html)
                ?? firstGroup(#"std_person_id\s*[:=]\s*['"]?(\d+)"#, in: html),
            businessType: firstGroup(#"bizTypeId\s*[:=]\s*['"]?(\d+)"#, in: html) ?? "2"
        )
    }

    /// 少数部署会把业务字段包在 data 或 result 里，取带 lessonIds 的那一层。
    static func courseData(_ text: String) -> JSON? {
        guard let root = JSON(text: text) else { return nil }
        return [root["data"], root["result"], root].first { $0.has("lessonIds") && $0["lessonIds"].array != nil }
    }

    // MARK: 作息表

    static func slots(_ text: String) -> [TimeSlot]? {
        guard let root = JSON(text: text) else { return nil }
        let result = root["result"].exists ? root["result"] : root["data"]["result"]
        let list = result["courseUnitList"].array ?? result["units"].array
            ?? root["courseUnitList"].array ?? root["units"].array ?? []
        let slots = list.compactMap { item -> TimeSlot? in
            guard let index = item["indexNo"].int, let start = hhmm(item["startTime"]), let end = hhmm(item["endTime"])
            else { return nil }
            return TimeSlot(index: index, hhmm: start, end)
        }
        return slots.isEmpty ? nil : slots.sorted { $0.index < $1.index }
    }

    // MARK: 课程

    private struct Group {
        var lessonID: String
        var weekday: Int
        var start: Int
        var end: Int
        var room: String
        var teachersByWeek: [Int: String] = [:]
    }

    /// 返回 nil 表示内容无法识别，空数组表示这学期没有课。
    static func meetings(_ text: String, courseData: JSON, slots: [TimeSlot]) -> [CourseMeeting]? {
        guard let root = JSON(text: text) else { return nil }
        let result = root["result"].object != nil ? root["result"]
            : root["data"]["result"].object != nil ? root["data"]["result"] : root
        guard let schedules = result["scheduleList"].array ?? result["schedules"].array else { return nil }

        let lessons = index(result["lessonList"].array ?? result["lessons"].array ?? [])
        let extraLessons = index(courseData["lessons"].array ?? [])
        let flags = courseData["lessonId2Flag"]

        var order: [String] = []
        var grouped: [String: Group] = [:]
        for item in schedules {
            guard let lessonID = item.firstString("lessonId", "id"), isPublished(flags, lessonID),
                  let weekday = item["weekday"].int, (1...7).contains(weekday),
                  let start = hhmm(item["startTime"]) ?? item["startUnit"].int
            else { continue }
            let end = hhmm(item["endTime"]) ?? item["endUnit"].int ?? start
            let weeks = parseWeeks([item["weekIndex"], item["weekIndexes"], item["weeks"]].first { $0.exists })
            guard !weeks.isEmpty else { continue }

            let room = (item["room"].object != nil ? item["room"].firstString("nameZh", "name") : item["room"].string)
                ?? item["customPlace"].string ?? ""
            let teacher = cleanTeacher(item["personName"].string ?? "")
            let key = "\(lessonID)|\(weekday)|\(start)|\(end)|\(room)"
            var group = grouped[key] ?? Group(lessonID: lessonID, weekday: weekday, start: start, end: end, room: room)
            if grouped[key] == nil { order.append(key) }
            for week in weeks {
                group.teachersByWeek[week] = mergeTeachers(group.teachersByWeek[week] ?? "", teacher)
            }
            grouped[key] = group
        }

        var meetings: [CourseMeeting] = []
        for group in order.compactMap({ grouped[$0] }) {
            let lesson = lessons[group.lessonID]
            let extra = extraLessons[group.lessonID]
            guard let name = lessonName(lesson, extra),
                  let startUnit = unit(for: group.start, in: slots, isEnd: false),
                  let endUnit = unit(for: group.end, in: slots, isEnd: true), endUnit >= startUnit
            else { continue }

            // 同一时段不同周换老师时拆成多条，合上的课把老师合并。
            let fallback = assignedTeachers(lesson) ?? assignedTeachers(extra) ?? ""
            var weeksByTeacher: [String: [Int]] = [:]
            for (week, teacher) in group.teachersByWeek {
                weeksByTeacher[teacher.isEmpty ? fallback : teacher, default: []].append(week)
            }
            for (teacher, weeks) in weeksByTeacher {
                meetings.append(CourseMeeting(
                    name: name, weekday: group.weekday, startUnit: startUnit, endUnit: endUnit,
                    room: group.room.isEmpty ? nil : group.room,
                    teachers: teacher.isEmpty ? nil : teacher,
                    weeks: weeks.sorted()
                ))
            }
        }
        if !schedules.isEmpty && meetings.isEmpty { return nil }

        var seen = Set<CourseMeeting>()
        return meetings
            .sorted { ($0.weekday, $0.startUnit, $0.name, $0.weeks.first ?? 0) < ($1.weekday, $1.startUnit, $1.name, $1.weeks.first ?? 0) }
            .filter { seen.insert($0).inserted }
    }

    // MARK: 小工具

    private static func index(_ list: [JSON]) -> [String: JSON] {
        var result: [String: JSON] = [:]
        for item in list { if let id = item["id"].string { result[id] = item } }
        return result
    }

    private static func isPublished(_ flags: JSON, _ lessonID: String) -> Bool {
        guard flags.has(lessonID) else { return true }
        let flag = flags[lessonID]
        if let text = flag.raw as? String { return text.lowercased() == "publish" }
        if flag.object != nil { return flag["publish"].bool ?? true }
        return flag.bool ?? true
    }

    private static func lessonName(_ lesson: JSON?, _ extra: JSON?) -> String? {
        lesson?.firstString("courseName", "name") ?? lesson?["course"]["nameZh"].string
            ?? extra?["course"]["nameZh"].string ?? extra?["name"].string
    }

    private static func assignedTeachers(_ lesson: JSON?) -> String? {
        guard let list = lesson?["teacherAssignmentList"].array else { return nil }
        var names: [String] = []
        for item in list {
            let name = cleanTeacher(item["name"].string ?? item["person"]["nameZh"].string ?? "")
            if !name.isEmpty && !names.contains(name) { names.append(name) }
        }
        return names.isEmpty ? nil : names.joined(separator: "，")
    }

    /// 去掉姓名后面的工号，例如“张三(12345)”。
    private static func cleanTeacher(_ raw: String) -> String {
        raw.replacingOccurrences(of: #"[(（]\d+[)）]"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    private static func mergeTeachers(_ left: String, _ right: String) -> String {
        var names: [String] = []
        for part in (left + "," + right).split(whereSeparator: { ",，".contains($0) }) {
            let name = part.trimmingCharacters(in: .whitespaces)
            if !name.isEmpty && !names.contains(name) { names.append(name) }
        }
        return names.joined(separator: "，")
    }

    private static func minutes(_ hhmm: Int) -> Int { hhmm / 100 * 60 + hhmm % 100 }

    /// 把 805 这样的时间对应到第几节。先找完全一致的，再找落在课内的，最后取 90 分钟内最近的。
    static func unit(for value: Int, in slots: [TimeSlot], isEnd: Bool) -> Int? {
        let time = minutes(value)
        func edge(_ slot: TimeSlot) -> Int { isEnd ? slot.end : slot.start }
        // 正常返回的是钟点；小于 100 的只能是节次。
        if value < 100 { return slots.contains { $0.index == value } ? value : nil }
        if let exact = slots.first(where: { edge($0) == time }) { return exact.index }
        if let inside = slots.first(where: { ($0.start...$0.end).contains(time) }) { return inside.index }
        guard let nearest = slots.min(by: { abs(edge($0) - time) < abs(edge($1) - time) }),
              abs(edge(nearest) - time) <= 90 else { return nil }
        return nearest.index
    }

    static func hhmm(_ value: JSON) -> Int? {
        if let text = value.raw as? String, text.contains(":") {
            let parts = text.split(separator: ":").map { Int($0.trimmingCharacters(in: .whitespaces)) }
            guard parts.count >= 2, let hour = parts[0], let minute = parts[1] else { return nil }
            return hour * 100 + minute
        }
        return value.int
    }

    static func parseWeeks(_ value: JSON?) -> Set<Int> {
        guard let value else { return [] }
        if let list = value.array {
            return list.reduce(into: Set<Int>()) { $0.formUnion(parseWeeks($1)) }
        }
        if let text = value.raw as? String { return parseWeekText(text) }
        if let number = value.int, number > 0 { return [number] }
        return []
    }

    /// 支持“1-8周”“1-15(单)”“2,4,6”等写法。
    static func parseWeekText(_ text: String) -> Set<Int> {
        var weeks = Set<Int>()
        var rest = text
        for match in groups(#"(\d+)\s*[-~至]\s*(\d+)"#, in: text) {
            if let start = Int(match[1]), let end = Int(match[2]), (1...40).contains(start), start <= end, end <= 40 {
                weeks.formUnion(start...end)
            }
            rest = rest.replacingOccurrences(of: match[0], with: " ")
        }
        for match in groups(#"(\d+)"#, in: rest) {
            if let week = Int(match[1]), (1...40).contains(week) { weeks.insert(week) }
        }
        let odd = text.contains("单"), even = text.contains("双")
        if odd != even { weeks = weeks.filter { ($0 % 2 == 1) == odd } }
        return weeks
    }

    static func plainText(_ html: String) -> String {
        var text = html.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        for (entity, value) in [("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&amp;", "&")] {
            text = text.replacingOccurrences(of: entity, with: value)
        }
        return text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    static func groups(_ pattern: String, in text: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).map { match in
            (0..<match.numberOfRanges).map { index in
                Range(match.range(at: index), in: text).map { String(text[$0]) } ?? ""
            }
        }
    }

    static func firstGroup(_ pattern: String, in text: String) -> String? {
        guard let value = groups(pattern, in: text).first?.last, !value.isEmpty else { return nil }
        return value
    }
}
