import XCTest
@testable import Core

final class CoreTests: XCTestCase {
    func testSignatureMatchesReference() {
        // 对照值由 Python 按同一算法独立算出。
        let raw = "m=user&a=userLoginCas&school=dlut&phone_type=iPhone%20Air&os_version=26.2&x=a*b"
        XCTAssertEqual(WhistleSigner.mutate("a~Z9:<q0"), "a=Z+:BqK")
        XCTAssertEqual(
            WhistleSigner.sign(raw, timestamp: 1766400000, nonce: "0123456789abcdef", seed: "a~Z9:<q0"),
            "c96f842ab5b7d4ebe46bb405125be1f50c72f017e5519d446dd2fe7675173a36"
        )
    }

    func testFormEncoding() {
        XCTAssertEqual(FormEncoding.encode("a b/c"), "a%20b%2Fc")
        XCTAssertEqual(FormEncoding.encode("大工"), "%E5%A4%A7%E5%B7%A5")
        XCTAssertEqual(FormEncoding.encode("a-b_c.d*e"), "a-b_c.d*e")
        XCTAssertEqual(FormEncoding.append([("k", "v w")], to: "https://x.cn/a?b=1#/home"), "https://x.cn/a?b=1&k=v%20w#/home")
        XCTAssertEqual(FormEncoding.append([("k", "v")], to: "https://x.cn/a"), "https://x.cn/a?k=v")
    }

    func testCookieMatching() {
        var jar = CookieJar()
        let later = Date().addingTimeInterval(3600)
        jar.store(StoredCookie(name: "whistlekey", value: "K", domain: "dlut.edu.cn", hostOnly: false, expires: later))
        jar.store(StoredCookie(name: "CASTGC", value: "old", domain: "sso.dlut.edu.cn", hostOnly: true, expires: later))
        jar.store(StoredCookie(name: "CASTGC", value: "new", domain: "sso.dlut.edu.cn", hostOnly: true, path: "/cas", expires: later))
        XCTAssertEqual(jar.header(for: URL(string: "https://sso.dlut.edu.cn/cas/login?x=1")!), "whistlekey=K; CASTGC=new")
        XCTAssertEqual(jar.header(for: URL(string: "https://sso.dlut.edu.cn/castle")!), "whistlekey=K; CASTGC=old")
        XCTAssertEqual(jar.header(for: URL(string: "http://jxgl.dlut.edu.cn/student")!), "whistlekey=K")
        XCTAssertNil(jar.header(for: URL(string: "https://evil-dlut.edu.cn/")!))
        XCTAssertNil(jar.header(for: URL(string: "https://example.com/")!))
    }

    func testWeekText() {
        XCTAssertEqual(TimetableParser.parseWeekText("1-8周"), Set(1...8))
        XCTAssertEqual(TimetableParser.parseWeekText("1-15(单)"), [1, 3, 5, 7, 9, 11, 13, 15])
        XCTAssertEqual(TimetableParser.parseWeekText("2-8双,11周"), [2, 4, 6, 8])
        XCTAssertEqual(TimetableParser.parseWeekText("第3周"), [3])
        XCTAssertEqual(TimetableParser.parseWeekText("1-4,6,8-9周"), [1, 2, 3, 4, 6, 8, 9])
    }

    func testUnits() {
        let s = TimeSlot.standard
        XCTAssertEqual(TimetableParser.unit(for: 800, in: s, isEnd: false), 1)
        XCTAssertEqual(TimetableParser.unit(for: 935, in: s, isEnd: true), 2)
        XCTAssertEqual(TimetableParser.unit(for: 1000, in: s, isEnd: false), 3)
        XCTAssertEqual(TimetableParser.unit(for: 5, in: s, isEnd: false), 5)
        XCTAssertNil(TimetableParser.unit(for: 300, in: s, isEnd: false))
    }

    func testWeeksAcrossCacheAndYear() {
        let now = Fixture.date(2026, 12, 22, 9, 20)
        let table = Fixture.table(now: now)
        XCTAssertEqual(table.week(on: now), 17)
        XCTAssertEqual(table.week(on: Fixture.date(2026, 12, 27, 23, 59)), 17)
        XCTAssertEqual(table.week(on: Fixture.date(2026, 12, 28, 0, 0)), 18)
        XCTAssertEqual(table.week(on: Fixture.date(2027, 1, 4, 8, 0)), 19)
        XCTAssertNil(table.week(on: Fixture.date(2026, 8, 1, 8, 0)))
        XCTAssertEqual(SchoolCalendar.weekday(of: now), 2)
        XCTAssertEqual(SchoolCalendar.weekday(of: Fixture.date(2026, 12, 27, 12, 0)), 7)
    }

    func testCurrentAndNextClass() {
        let table = Fixture.table(now: Fixture.date(2026, 12, 22, 9, 20))
        // 周二 9:20 正在上大学英语。
        XCTAssertEqual(table.currentOrNext(after: Fixture.date(2026, 12, 22, 9, 20))?.meeting.name, "大学英语")
        // 9:36 下课了，下一节是线性代数。
        XCTAssertEqual(table.currentOrNext(after: Fixture.date(2026, 12, 22, 9, 36))?.meeting.name, "线性代数")
        // 晚上没课了，跳到周三。
        let next = table.currentOrNext(after: Fixture.date(2026, 12, 22, 21, 0))
        XCTAssertEqual(next?.meeting.name, "工科数学分析")
        XCTAssertEqual(next?.start, Fixture.date(2026, 12, 23, 8, 0))
        // 周六找到下周一。
        XCTAssertEqual(table.currentOrNext(after: Fixture.date(2026, 12, 26, 10, 0))?.start, Fixture.date(2026, 12, 28, 8, 0))
    }

    func testGridPositions() {
        let grid = GridMetrics(slots: TimeSlot.standard, unit: 60)
        XCTAssertEqual(grid.top(1), 0); XCTAssertEqual(grid.top(3), 120)
        XCTAssertEqual(grid.top(5), 240 + 12); XCTAssertEqual(grid.top(9), 480 + 24)
        XCTAssertEqual(grid.total, 720 + 24); XCTAssertEqual(grid.height(from: 5, to: 7), 180)
        XCTAssertNil(grid.offset(minute: 7 * 60)); XCTAssertNil(grid.offset(minute: 22 * 60))
        XCTAssertEqual(grid.offset(minute: 8 * 60), 0); XCTAssertEqual(grid.offset(minute: 8 * 60 + 45), 60)
        XCTAssertEqual(grid.offset(minute: 13 * 60 + 30), 252)
        var last: CGFloat = -1
        for minute in stride(from: 480, through: 21 * 60 + 15, by: 1) { let y = grid.offset(minute: minute)!; XCTAssertGreaterThanOrEqual(y, last); last = y }
    }

    func testExamTimes() {
        let now = Fixture.date(2026, 12, 22, 9, 0)
        let full = ExamParser.timeRange("2026-12-28 09:00~11:00", now: now)
        XCTAssertEqual(full?.start, Fixture.date(2026, 12, 28, 9, 0))
        XCTAssertEqual(full?.end, Fixture.date(2026, 12, 28, 11, 0))
        let crossing = ExamParser.timeRange("1月6日 13：30－15：30", now: now)
        XCTAssertEqual(crossing?.start, Fixture.date(2027, 1, 6, 13, 30))
        XCTAssertEqual(crossing?.end, Fixture.date(2027, 1, 6, 15, 30))
        XCTAssertEqual(ExamParser.timeRange("2027年1月8日 8:00", now: now)?.start, Fixture.date(2027, 1, 8, 8, 0))
        XCTAssertEqual(ExamParser.timeRange("2026-12-30 13:30:00-2026-12-30 15:30:00", now: now)?.end, Fixture.date(2026, 12, 30, 15, 30))
        XCTAssertNil(ExamParser.timeRange("时间待定", now: now))
        XCTAssertNil(ExamParser.timeRange("9:00-11:00", now: now))
    }

    func testExamScriptStates() {
        let now = Fixture.date(2026, 12, 22, 9, 0)
        if case .waiting(let next) = ExamParser.state(from: #"{"ready":false,"needLogin":false,"nextUrl":"http://a/info/1"}"#, now: now) {
            XCTAssertEqual(next, "http://a/info/1")
        } else { XCTFail() }
        if case .needLogin = ExamParser.state(from: #"{"ready":false,"needLogin":true}"#, now: now) {} else { XCTFail() }
        let ready = #"{"ready":true,"selectedSemester":"2026秋","exams":[{"courseName":"大学物理","examTime":"2026-12-28 09:00~11:00","place":"综一 101","seat":"7","type":"期末","status":"","remark":""}]}"#
        guard case .ready(let board) = ExamParser.state(from: ready, now: now) else { return XCTFail() }
        XCTAssertEqual(board.exams.first?.seat, "7")
        XCTAssertNil(board.exams.first?.status)
        XCTAssertEqual(board.exams.first?.daysLeft(from: now), 6)
        let tables = #"{"ready":true,"tables":[{"headers":["课程代码","课程名称","考试时间","考试地点"],"rows":[["001","线性代数","2026-12-20 09:00-11:00","综二"]]}]}"#
        guard case .ready(let old) = ExamParser.state(from: tables, now: now) else { return XCTFail() }
        XCTAssertEqual(old.finished(at: now).map(\.courseName), ["线性代数"])
        XCTAssertEqual(old.exams.first?.place, "综二")
    }

    func testBalance() {
        XCTAssertEqual(CardBalance.parse(#"{"errcode":0,"data":[{"title":"玉兰卡余额","value":"￥1,086.50元"}]}"#)?.amount, "1086.50")
        XCTAssertEqual(CardBalance.parse(#"{"data":{"title":"x","value":12.5}}"#)?.amount, "12.5")
        XCTAssertNil(CardBalance.parse(#"{"errcode":10001,"errmsg":"verify failed"}"#))
        XCTAssertNil(CardBalance.parse("<html></html>"))
    }

    func testServiceLinksAndCategories() {
        func service(_ name: String, _ kind: String) -> SchoolService {
            SchoolService(id: name, name: name, summary: "", url: "https://a.cn/x#/y", kind: kind, iconURL: nil)
        }
        XCTAssertEqual(service("a", "websso").signedURL(verify: "v"), "https://a.cn/x?ip=service.m.dlut.edu.cn&verify=v#/y")
        XCTAssertEqual(service("a", "proxy").signedURL(verify: "v"), "https://a.cn/x?token=v#/y")
        XCTAssertEqual(service("a", "lightapp").signedURL(verify: "v"), "https://a.cn/x#/y")
        XCTAssertEqual(ServiceCategory.of(service("智慧图书馆", "")), .library)
        XCTAssertEqual(ServiceCategory.of(service("体质测评", "")), .sport)
        XCTAssertEqual(ServiceCategory.of(service("成绩查询", "")), .study)
        XCTAssertEqual(ServiceCategory.of(service("智慧学工", "")), .office)
    }

    func testKeyPadCoversEveryPrintableCharacter() {
        let keys = [KeyLayout.Page.lower, .upper, .symbols].flatMap { KeyLayout.rows($0).flatMap { $0 } }
        for code in UInt8(0x21)...0x7E {
            XCTAssertTrue(keys.contains(String(UnicodeScalar(code))), "缺少 \(UnicodeScalar(code))")
        }
        for page in [KeyLayout.Page.lower, .upper, .symbols] {
            for row in KeyLayout.rows(page) { XCTAssertEqual(Set(row).count, row.count) }
        }
    }

    func testDemoDataIsConsistent() {
        let now = Fixture.date(2026, 12, 22, 9, 20)
        let table = DemoData.timetable(now: now)
        XCTAssertEqual(table.week(on: now), DemoData.week)
        // 同一周同一时段不能有两门课。
        for week in 1...table.weekCount {
            var used = Set<Int>()
            for meeting in table.meetings(inWeek: week) {
                for unit in meeting.startUnit...meeting.endUnit {
                    XCTAssertTrue(used.insert(meeting.weekday * 100 + unit).inserted, "\(meeting.name) 第\(week)周冲突")
                }
            }
        }
        XCTAssertEqual(DemoData.exams(now: now).upcoming(at: now).count, 4)
        let data = try! JSONEncoder().encode(table)
        XCTAssertEqual(try! JSONDecoder().decode(Timetable.self, from: data), table)
    }
}

enum Fixture {
    static func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int) -> Date {
        SchoolCalendar.calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }
    static func table(now: Date) -> Timetable { DemoData.timetable(now: now) }
}
