import XCTest
@testable import Core

final class OwnCourseTests: XCTestCase {
    /// 2026-12-23 是周三，第 16 周。
    private let monday = SchoolCalendar.calendar.date(from: DateComponents(year: 2026, month: 9, day: 7))!
    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        SchoolCalendar.calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private func meeting(_ name: String, _ weekday: Int, _ start: Int, _ end: Int, weeks: [Int] = Array(1...18)) -> CourseMeeting {
        CourseMeeting(name: name, weekday: weekday, startUnit: start, endUnit: end, room: "A1", teachers: nil, weeks: weeks)
    }

    private func table(_ meetings: [CourseMeeting]) -> Timetable {
        Timetable(semesterName: "秋", meetings: meetings, slots: TimeSlot.standard, firstMonday: monday)
    }

    private func course(_ name: String = "训练", weeks: [Int] = Array(1...18), _ times: [OwnCourse.Time], semester: String? = "秋") -> OwnCourse {
        OwnCourse(name: name, teachers: " ", weeks: weeks, times: times, semesterName: semester)
    }

    func testAddingOwnCourses() {
        let own = course(" 训练 ", weeks: [16, 2], [.init(weekday: 3, startUnit: 9, endUnit: 10, room: " 体育馆 "), .init(weekday: 5, startUnit: 4, endUnit: 3)])
        let all = table([meeting("物理", 3, 1, 2)]).adding([own, course("去年的", [.init(weekday: 1, startUnit: 1, endUnit: 1)], semester: "春")])
        XCTAssertEqual(all.meetings.map(\.name), ["物理", "训练", "训练"], "别的学期加的不显示")
        XCTAssertEqual(all.meetings[1].room, "体育馆"); XCTAssertNil(all.meetings[2].room); XCTAssertNil(all.meetings[1].teachers)
        XCTAssertEqual(all.meetings[1].weeks, [2, 16]); XCTAssertEqual(all.meetings[1].ownID, own.id)
        XCTAssertEqual([all.meetings[2].startUnit, all.meetings[2].endUnit], [3, 4], "开始和结束填反了也能用")
        XCTAssertEqual(all.sessions(on: at(23, 8)).map(\.meeting.name), ["物理", "训练"])
    }

    func testReadyOnlyWhenFilled() {
        var own = course("  ", [.init(weekday: 1, startUnit: 1, endUnit: 1)])
        XCTAssertFalse(own.isReady)
        own.name = "课"; XCTAssertTrue(own.isReady)
        own.weeks = []; XCTAssertFalse(own.isReady)
    }

    func testClashes() {
        let own = course(weeks: [1, 3], [.init(weekday: 3, startUnit: 2, endUnit: 3)])
        let all = table([meeting("撞", 3, 3, 4), meeting("不同周", 3, 3, 4, weeks: [2]), meeting("挨着", 3, 4, 5), meeting("不同天", 4, 2, 3)]).adding([own])
        XCTAssertEqual(all.clashes(with: own).map(\.name), ["撞"])
    }

    func testLanesPutClashesSideBySide() {
        let lanes = table([meeting("甲", 1, 1, 4), meeting("乙", 1, 1, 2), meeting("丙", 1, 3, 4), meeting("丁", 1, 5, 6), meeting("戊", 2, 1, 2)]).lanes(inWeek: 1)
        let text = lanes.map { "\($0.meeting.name)\($0.index)/\($0.count)" }
        XCTAssertEqual(Set(text), ["乙0/2", "甲1/2", "丙0/2", "丁0/1", "戊0/1"])
    }

    func testOldTimetableStillReads() throws {
        let old = #"{"name":"物理","weekday":1,"startUnit":1,"endUnit":2,"weeks":[1]}"#
        let meeting = try JSONDecoder().decode(CourseMeeting.self, from: Data(old.utf8))
        XCTAssertNil(meeting.ownID)
        XCTAssertEqual(meeting.id, "物理|1|1|2|||1-1-1")
    }

    func testClassAlerts() {
        // 周三：1-2 节 8:00–9:35，3-4 节 10:05–11:40，5 节 13:30–14:15，6 节 14:20–15:05。周四没课，周五 1 节。
        let all = table([meeting("甲", 3, 1, 2), meeting("乙", 3, 3, 4), meeting("丙", 3, 5, 5), meeting("丁", 3, 6, 6), meeting("戊", 5, 1, 1)])
        let alerts = ClassAlert.upcoming(in: all, minutesBefore: 30, now: at(23, 7))
        XCTAssertEqual(alerts.prefix(5).map(\.name), ["甲", "乙", "丙", "丁", "戊"])
        XCTAssertEqual(alerts.prefix(5).map(\.showsAt), [at(23, 7, 30), at(23, 9, 35), at(23, 13), at(23, 14, 15), at(25, 7, 30)], "上一节没下课就等它下课")
        XCTAssertEqual(alerts[1].start, at(23, 10, 5)); XCTAssertEqual(alerts[1].end, at(23, 11, 40))
        // 已经下课的不要，正在上的还在。
        XCTAssertEqual(ClassAlert.upcoming(in: all, minutesBefore: 15, now: at(23, 11, 0)).first?.name, "乙")
        XCTAssertEqual(ClassAlert.upcoming(in: all, minutesBefore: 15, now: at(23, 11, 40)).first?.name, "丙")
        XCTAssertEqual(ClassAlert.upcoming(in: all, minutesBefore: 15, now: at(23, 11, 40)).first?.showsAt, at(23, 13, 15))
    }

    func testSlotsForClosing() {
        let all = table([meeting("甲", 3, 1, 2), meeting("乙", 3, 3, 4), meeting("丙", 3, 5, 5), meeting("丁", 3, 6, 6), meeting("戊", 5, 1, 1)])
        func names(_ minutes: Int, _ limit: Int, closes: Bool = true) -> [String] {
            ClassAlert.slots(for: ClassAlert.upcoming(in: all, minutesBefore: minutes, now: at(23, 7)), limit: limit, closes: closes).map {
                switch $0 {
                case .show(let alert): alert.name
                case .close(let alert): alert.name + "收"
                }
            }
        }
        XCTAssertEqual(names(15, 5), ["甲", "甲收", "乙", "乙收", "丙"], "名额用完就停，后面的改发通知")
        XCTAssertEqual(names(15, 4), ["甲", "甲收", "乙", "乙收"])
        // 提前 30 分钟时，甲一下课乙就上岛，丙丁也是紧挨着的，不用单独收。
        XCTAssertEqual(names(30, 5), ["甲", "乙", "乙收", "丙", "丁"])
        XCTAssertEqual(names(15, 5, closes: false), ["甲", "乙", "丙", "丁", "戊"])
        XCTAssertEqual(names(15, 0), [])
        // 收的时间是下课后一分钟，下一节在这一分钟里上岛才算接着。
        var first = ClassAlert.trial(at: at(23, 8)), second = first
        XCTAssertEqual(first.closesAt.timeIntervalSince(first.end), 60)
        (second.name, second.showsAt) = ("下一节", first.closesAt)
        XCTAssertEqual(ClassAlert.slots(for: [first, second], limit: 5, closes: true), [.show(first), .show(second), .close(second)])
        second.showsAt = first.closesAt + 1
        XCTAssertEqual(ClassAlert.slots(for: [first, second], limit: 5, closes: true).count, 4)
        first.end += 600
        XCTAssertEqual(ClassAlert.slots(for: [first, second], limit: 5, closes: true).count, 4, "还没下课就上岛的不算")
    }

    func testOverlappingClassesDoNotShowAfterTheyStart() {
        let all = table([meeting("甲", 3, 1, 4), meeting("乙", 3, 3, 4)])
        let alerts = ClassAlert.upcoming(in: all, minutesBefore: 15, now: at(23, 7), days: 1)
        XCTAssertEqual(alerts.map(\.showsAt), [at(23, 7, 45), at(23, 10, 5)])
        XCTAssertNotEqual(alerts[0].id, alerts[1].id)
    }

    func testSampleTimetableTakesTheDemoCourse() {
        let now = at(23, 9)
        let all = DemoData.timetable(now: now).adding([DemoData.ownCourse])
        XCTAssertTrue(all.meetings.contains { $0.ownID == DemoData.ownCourse.id })
        XCTAssertEqual(all.clashes(with: DemoData.ownCourse).count, 0)
    }
}
