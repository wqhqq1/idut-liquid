import XCTest
@testable import Core

final class FakeSports: HTTPTransport, @unchecked Sendable {
    var replies: [String: String] = [:]
    var asked: [HTTPRequest] = []
    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        asked.append(request)
        let key = replies.keys.first { request.url.path.hasSuffix($0) }
        return HTTPResponse(status: key == nil ? 302 : 200, body: key.flatMap { replies[$0] } ?? "", url: request.url, location: nil)
    }
}

final class SportsTests: XCTestCase {
    let now = Fixture.date(2026, 12, 23, 7, 40)
    let pass = SportsPass(base: SportsPlatform.tunnel + "/", headers: ["Authorization": "T"], userID: "77", cookie: "a=1")

    func testSignatureAndAddress() {
        XCTAssertEqual(SportsPlatform.sign(["b": "2", "a": "1", "c": "3", "sign": "x", "empty": ""]), "ADEE96D6A3867BB96BAAF4046E61F45EA82EA1FF")
        XCTAssertEqual(SportsPlatform.tunneled("http://202.118.65.138:8081/mobilenew/#/index"), SportsPlatform.tunnel + "/mobilenew/#/index")
        XCTAssertEqual(SportsPlatform.tunneled("https://webvpn.dlut.edu.cn/http-8081/x?u=http://202.118.65.138:8081/"), "https://webvpn.dlut.edu.cn/http-8081/x?u=http://202.118.65.138:8081/")
        // 和已知可用的校园地图入口用的是同一把钥匙，前 16 字节必须一样。
        XCTAssertTrue(SportsPlatform.tunnel.contains(SchoolLinks.campusMap.dropFirst("https://webvpn.dlut.edu.cn/http/".count).prefix(32)))
    }

    func testCountsWithCredits() {
        let text = #"{"status":"PASS","dataList":[{"enduranceNum":"14","communityNum":"13","oncampusNum":"3","totalNum":"30"},{"enduranceNum":"30"}]}"#
        let count = SportsPlatform.count(results: text, required: nil, now: now)
        XCTAssertEqual(count, SportsCount(done: 27, required: 30, runs: 14, clubs: 13, contests: 3, readAt: now))
        XCTAssertEqual(count?.leftText, "还差 3 次"); XCTAssertEqual(count?.isFinished, false)
        XCTAssertEqual(SportsPlatform.count(results: #"{"status":"PASS","data":{"enduranceNum":5}}"#, required: 24, now: now)?.left, 19)
        XCTAssertNil(SportsPlatform.count(results: #"{"status":"FAIL","msg":"您的会话已经过期"}"#, required: nil, now: now))
        XCTAssertNil(SportsPlatform.count(results: "<html>", required: nil, now: now))
        XCTAssertEqual(SportsCount(done: 34, readAt: now).progress, 1); XCTAssertEqual(SportsCount(done: 34, readAt: now).leftText, "这学期已完成")
    }

    func testCountsFromRunPage() {
        let whole = #"{"status":"PASS","isRun":"0","extExercise":{"completion_progress":{"term_require":"30","term_completion":"9"}}}"#
        XCTAssertEqual(SportsPlatform.count(rule: whole, now: now), SportsCount(done: 9, required: 30, readAt: now))
        let halves = #"{"status":"PASS","extExercise":{"completion_progress":{"term_am_require":12,"term_pm_require":18,"term_am_completion":4,"term_pm_completion":6}}}"#
        XCTAssertEqual(SportsPlatform.count(rule: halves, now: now), SportsCount(done: 10, required: 30, readAt: now))
        XCTAssertNil(SportsPlatform.count(rule: #"{"status":"PASS","isRun":"0"}"#, now: now))
    }

    func testReaderFallsBackAndReportsExpiry() async throws {
        let sports = FakeSports(), reader = SportsReader(transport: sports)
        sports.replies = ["selectResultList": #"{"status":"PASS","dataList":[{"enduranceNum":"14"}]}"#]
        let first = try await reader.count(with: pass, required: 28, now: now)
        XCTAssertEqual(first.done, 14); XCTAssertEqual(first.required, 28)
        XCTAssertEqual(sports.asked[0].url.absoluteString, pass.base + "crmTesult/selectResultList")
        XCTAssertEqual(sports.asked[0].headers["Authorization"], "T"); XCTAssertEqual(sports.asked[0].headers["Cookie"], "a=1")
        XCTAssertEqual(JSON(text: sports.asked[0].body!)?["sign"].string, SportsPlatform.sign(["userId": "77"]))
        sports.replies = ["findExeRule": #"{"status":"PASS","x":{"completion_progress":{"term_completion":3}}}"#]
        let second = try await reader.count(with: pass, required: nil, now: now)
        XCTAssertEqual(second.done, 3)
        sports.replies = [:]
        do { _ = try await reader.count(with: pass, required: nil, now: now); XCTFail() }
        catch { guard case .needLogin = error as? SchoolError else { return XCTFail("\(error)") } }
    }

    /// 要分得清是 WebVPN 不认了，还是平台自己的登录过期了。
    func testReaderSaysWhichLoginExpired() async {
        func reason(_ replies: [String: String]) async -> String? {
            let sports = FakeSports()
            sports.replies = replies
            do { _ = try await SportsReader(transport: sports).count(with: pass, required: nil, now: now); return nil } catch { return SchoolError.describe(error) }
        }
        let gateway = await reason([:]), platform = await reason(["selectResultList": #"{"status":"FAIL"}"#, "findExeRule": #"{"status":"FAIL"}"#])
        XCTAssertEqual(gateway, "WebVPN 的登录过期了（302）"); XCTAssertEqual(platform, "体育平台的登录过期了")
    }

    func testAttemptHidesSecretsAndKeepsNewest() {
        XCTAssertEqual(
            SportsAttempt.place(URL(string: SportsPlatform.tunnel + "/mobilenew/#/login?token=abc&userId=20230001")), "webvpn.dlut.edu.cn #/login"
        )
        XCTAssertEqual(SportsAttempt.place(URL(string: "https://sso.dlut.edu.cn/cas/login?service=x")), "sso.dlut.edu.cn/cas/login")
        XCTAssertEqual(SportsAttempt.place(URL(string: "https://a.cn/u/20230001/57787a7876706e323032336b65794024")), "a.cn/u/…/…")
        XCTAssertEqual(SportsAttempt.place(nil), "空白页")
        var history = SportsHistory()
        for index in 0..<40 {
            var attempt = SportsAttempt(at: now.addingTimeInterval(Double(index)))
            attempt.mark("走了一步", at: now.addingTimeInterval(Double(index) + 2.5))
            history.add(attempt)
        }
        XCTAssertEqual(history.attempts.count, SportsHistory.capacity)
        XCTAssertEqual(history.attempts.first?.at, now.addingTimeInterval(39)); XCTAssertEqual(history.attempts.first?.steps.first?.after, 2.5)
    }

    func testFindsEntry() {
        func service(_ name: String, _ url: String = "https://a.dlut.edu.cn") -> SchoolService { SchoolService(id: name, name: name, summary: "", url: url, kind: "websso") }
        XCTAssertEqual(SportsPlatform.entry(in: [service("运动场馆"), service("体质测评"), service("体育")])?.name, "体质测评")
        XCTAssertEqual(SportsPlatform.entry(in: [service("体质测评", ""), service("校园跑")])?.name, "校园跑")
        XCTAssertNil(SportsPlatform.entry(in: [service("图书馆")]))
    }

    func testWidgetKeepsNewerCount() {
        let old = SportsCount(done: 13, readAt: now), new = SportsCount(done: 14, readAt: now.addingTimeInterval(60))
        XCTAssertEqual(WidgetSnapshot(sports: old).keepingNewer(from: WidgetSnapshot(sports: new)).sports, new)
        XCTAssertEqual(WidgetSnapshot(sports: new).keepingNewer(from: WidgetSnapshot(sports: old)).sports, new)
        XCTAssertEqual(WidgetSnapshot(sports: old).keepingNewer(from: WidgetSnapshot()).sports, old)
        XCTAssertFalse(old.isDue(at: now.addingTimeInterval(18 * 60))); XCTAssertTrue(old.isDue(at: now.addingTimeInterval(19 * 60)))
    }
}

final class ExamReminderTests: XCTestCase {
    private func exam(_ name: String, _ start: Date?, place: String? = "示例楼 A203", seat: String? = "37") -> Exam {
        Exam(courseName: name, timeText: "", place: place, seat: seat, start: start)
    }

    func testDefaultRemindsADayAndAnHourBefore() {
        let start = Fixture.date(2026, 12, 28, 13, 30), now = Fixture.date(2026, 12, 23, 7, 0)
        let alerts = ExamReminder.alerts(for: [exam("线性代数", start), exam("待定", nil)], ExamReminder.usual, now: now)
        XCTAssertEqual(alerts.map(\.at), [Fixture.date(2026, 12, 27, 13, 30), Fixture.date(2026, 12, 28, 12, 30)])
        XCTAssertEqual(alerts.map(\.title), ["线性代数考试", "线性代数考试"])
        XCTAssertEqual(alerts.map(\.body), ["明天 13:30 开考，还有 1 天。示例楼 A203，座位 37", "今天 13:30 开考，还有 1 小时。示例楼 A203，座位 37"])
        XCTAssertEqual(Set(alerts.map(\.id)).count, 2)
    }

    func testSkipsWhatHasPassed() {
        let start = Fixture.date(2026, 12, 23, 9, 0)
        let exams = [exam("甲", start, place: nil, seat: nil)]
        XCTAssertEqual(ExamReminder.alerts(for: exams, ExamReminder.usual, now: Fixture.date(2026, 12, 23, 7, 59)).map(\.body), ["今天 9:00 开考，还有 1 小时。地点待定"])
        XCTAssertTrue(ExamReminder.alerts(for: exams, ExamReminder.usual, now: Fixture.date(2026, 12, 23, 8, 0)).isEmpty)
        XCTAssertTrue(ExamReminder.alerts(for: exams, ExamReminder.choices, now: start).isEmpty)
        XCTAssertTrue(ExamReminder.alerts(for: exams, [], now: Fixture.date(2026, 12, 1, 0, 0)).isEmpty)
    }

    func testKeepsWithinSystemLimit() {
        let now = Fixture.date(2026, 12, 1, 0, 0)
        let many = (0..<30).map { exam("课\($0)", Fixture.date(2026, 12, 20, 8, $0)) }
        let alerts = ExamReminder.alerts(for: many, ExamReminder.choices, now: now)
        XCTAssertEqual(alerts.count, ExamReminder.capacity)
        XCTAssertEqual(alerts.map(\.at), alerts.map(\.at).sorted())
    }

    func testLengths() {
        XCTAssertEqual([1440, 60, 90, 2880, 15, 1500].map { ExamReminder(minutes: $0).title }, ["提前 1 天", "提前 1 小时", "提前 1 小时 30 分钟", "提前 2 天", "提前 15 分钟", "提前 1 天 1 小时"])
        XCTAssertEqual(ExamReminder.choices, ExamReminder.choices.sorted())
    }
}
