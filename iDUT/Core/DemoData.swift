import Foundation

/// 演示模式的数据。全部是编的，不对应任何真实的人、课程安排或余额。
enum DemoData {
    static let name = "示例同学"
    static let studentNumber = "演示账号"
    static let balance = SampleData.balance
    static let week = SampleData.week
    static func waterCode(now: Date) -> WaterCode { WaterCode(digits: "482913", issuedAt: now) }

    static func timetable(now: Date) -> Timetable { SampleData.timetable(now: now) }

    static func exams(now: Date) -> ExamBoard {
        func exam(_ name: String, day: Int, _ hour: Int, _ minute: Int, length: Int, _ place: String, _ seat: String) -> Exam {
            let calendar = SchoolCalendar.calendar
            let base = calendar.startOfDay(for: now)
            let start = calendar.date(byAdding: .minute, value: day * 1440 + hour * 60 + minute, to: base)
            let end = start?.addingTimeInterval(Double(length) * 60)
            let text = zipText(start, end)
            return Exam(courseName: name, timeText: text, place: place, seat: seat, kind: "期末考试", status: nil, remark: nil, start: start, end: end)
        }
        return ExamBoard(semesterName: "演示学期", exams: [
            exam("批判性阅读与写作", day: 3, 9, 0, length: 120, "示例楼 D110", "12"),
            exam("线性代数", day: 8, 13, 30, length: 120, "示例楼 A203", "37"),
            exam("大学物理", day: 13, 9, 0, length: 120, "示例楼 B105", "08"),
            exam("工科数学分析", day: 16, 13, 30, length: 150, "示例楼 A201", "21"),
            exam("体育理论", day: -4, 15, 0, length: 60, "体育馆", "05")
        ])
    }

    private static func zipText(_ start: Date?, _ end: Date?) -> String {
        guard let start, let end else { return "时间待定" }
        return "\(SchoolCalendar.monthDay(start)) \(SchoolCalendar.time(start))-\(SchoolCalendar.time(end))"
    }

    static let services: [SchoolService] = [
        ("智慧学工", "请假、奖助和综合测评"), ("办事大厅", "校内业务在线办理"), ("成绩查询", "历年成绩与绩点"),
        ("图书借阅", "在借图书与续借"), ("智慧图书馆", "座位预约与馆藏检索"), ("活动报名", "讲座与校园活动"),
        ("大工教务", "选课、培养方案与考试"), ("体质测评", "体测安排与成绩"), ("校园跑", "健身长跑记录"),
        ("网络自助", "流量与网费"), ("公寓报修", "宿舍维修申请"), ("校园班车", "班车时刻"),
        ("失物招领", "丢失与拾取登记"), ("校园地图", "教学楼与食堂位置"), ("就业信息", "宣讲会与招聘"),
        ("学生邮箱", "校内邮箱")
    ].map { SchoolService(id: "demo-\($0.0)", name: $0.0, summary: $0.1, url: "", kind: "demo", iconURL: nil) }
}
