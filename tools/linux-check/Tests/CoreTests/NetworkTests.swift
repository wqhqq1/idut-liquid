import XCTest
@testable import Core

/// 校园网流量和网费。数值是编的。
final class NetworkTests: XCTestCase {
    private let now = Fixture.date(2026, 12, 23, 10, 0)

    private func usage(_ json: String) -> NetworkUsage? { NetworkUsage.parse(JSON(text: json)!, now: now) }

    func testPicksTheUsageThatMatchesWhatIsLeft() {
        let same = usage(#"{"usedTraffic":61440.5,"dynamicUsedFlow":61440.50,"dynamicFreeFlow":153600,"fee":36.50,"dynamicRemainFlow":92159.50}"#)
        XCTAssertEqual(same?.used, 61440.5); XCTAssertEqual(same?.quotaGB, 150); XCTAssertEqual(same?.balance, "36.5")
        // 两个数不一样时，和“剩余”对得上的才算。
        XCTAssertEqual(usage(#"{"usedTraffic":99999,"dynamicUsedFlow":51200,"dynamicFreeFlow":153600,"dynamicRemainFlow":102400}"#)?.used, 51200)
        // 超出以后剩余是 0，都对不上，取大的。
        let over = usage(#"{"usedTraffic":"157696","dynamicUsedFlow":4096,"dynamicFreeFlow":153600,"dynamicRemainFlow":0.00}"#)
        XCTAssertEqual(over?.extraGB, 4); XCTAssertEqual(over?.leftGB, 0); XCTAssertEqual(over?.pace, .over); XCTAssertEqual(over?.paceText, "已超出，约 ¥4.0")
        // 学校没给套餐时按 150 GB 算；什么都没给就当没读到。
        XCTAssertEqual(usage(#"{"usedTraffic":0}"#)?.leftGB, 150); XCTAssertNil(usage(#"{"fee":1}"#))
    }

    func testComparesUsageWithTheMonth() {
        // 12 月 23 日 10 点，这个月过了 22.4 天，共 31 天。
        let calm = NetworkUsage(used: 75 * 1024, readAt: now)
        XCTAssertEqual(calm.projectedGB!, 75 / (22.0 + 10.0 / 24) * 31, accuracy: 0.001); XCTAssertEqual(calm.pace, .fine)
        XCTAssertEqual(calm.dailyGB(at: now), 75.0 / 9, accuracy: 0.001, "今天也算一天")
        let fast = NetworkUsage(used: 130 * 1024, readAt: now)
        XCTAssertEqual(fast.pace, .fast); XCTAssertEqual(fast.paceText, "照这样约超 29.8 GB")
        // 月初看不出快慢；上个月的数到这个月作废。
        let early = NetworkUsage(used: 20 * 1024, readAt: Fixture.date(2027, 1, 2, 8, 0))
        XCTAssertNil(early.projectedGB); XCTAssertEqual(early.pace, .fine)
        XCTAssertFalse(calm.isCurrent(at: Fixture.date(2027, 1, 1, 0, 5))); XCTAssertTrue(calm.isDue(at: Fixture.date(2027, 1, 1, 0, 5)))
        XCTAssertFalse(calm.isDue(at: now + 600)); XCTAssertTrue(calm.isDue(at: now + 1200))
        XCTAssertEqual([9.96, 75.34, 99.96, 150].map(NetworkUsage.text), ["10.0", "75.3", "100", "150"])
    }

    /// 每月 20 元按天扣，每天的钱数跟着当月天数变。
    func testCountsHowLongTheFeeLasts() {
        XCTAssertEqual(NetworkUsage.dailyFee(on: now), 20.0 / 31, accuracy: 0.0001)
        // 12 月剩 8 天要 5.16，1 月 20，剩下 11.34 够 2 月的 15 天。
        XCTAssertEqual(NetworkUsage.days(for: "36.50", from: now), 8 + 31 + 15)
        XCTAssertEqual(NetworkUsage.lastDay(for: "36.50", from: now).map(SchoolCalendar.monthDay), "2月15日")
        XCTAssertEqual(NetworkUsage.days(for: "0.00", from: now), 0); XCTAssertNil(NetworkUsage.days(for: "", from: now))
        XCTAssertEqual(NetworkUsage.days(for: "20", from: Fixture.date(2026, 12, 31, 12, 0)), 31, "正好够一整月")
        XCTAssertTrue(NetworkUsage.isLow("4", at: now)); XCTAssertFalse(NetworkUsage.isLow("5", at: now))
    }

    /// 小组件上的充值按钮：总是显示，或者不够七天时才出现。
    func testOffersRechargeWhenTheFeeRunsLow() {
        XCTAssertTrue(NetworkUsage.offersRecharge("36.50", always: true, whenLow: false, at: now)); XCTAssertTrue(NetworkUsage.offersRecharge(nil, always: true, whenLow: true, at: now))
        XCTAssertFalse(NetworkUsage.offersRecharge("36.50", always: false, whenLow: true, at: now)); XCTAssertTrue(NetworkUsage.offersRecharge("4.00", always: false, whenLow: true, at: now))
        XCTAssertTrue(NetworkUsage.offersRecharge("0.00", always: false, whenLow: true, at: now)); XCTAssertFalse(NetworkUsage.offersRecharge("0.00", always: false, whenLow: false, at: now))
        XCTAssertFalse(NetworkUsage.offersRecharge(nil, always: false, whenLow: true, at: now), "没读到余额时不乱提醒")
    }

    func testWidgetsRestAtNight() {
        func next(_ hour: Int, _ minute: Int) -> String {
            let date = WidgetSnapshot.nextRefresh(after: Fixture.date(2026, 12, 23, hour, minute))
            return "\(SchoolCalendar.monthDay(date)) \(SchoolCalendar.time(date))"
        }
        XCTAssertEqual(next(10, 0), "12月23日 10:20"); XCTAssertEqual(next(23, 35), "12月23日 23:55")
        XCTAssertEqual(next(23, 45), "12月24日 6:00"); XCTAssertEqual(next(3, 0), "12月23日 6:00"); XCTAssertEqual(next(5, 50), "12月23日 6:10")
    }

    func testKeepsTheNewerUsage() {
        let old = NetworkUsage(used: 1, readAt: now), new = NetworkUsage(used: 2, balance: "8.00", readAt: now + 60)
        XCTAssertEqual(WidgetSnapshot(usage: old).keepingNewer(from: WidgetSnapshot(usage: new)).usage, new)
        XCTAssertEqual(WidgetSnapshot(usage: new).keepingNewer(from: WidgetSnapshot(usage: old)).usage, new)
        XCTAssertEqual(WidgetSnapshot(usage: new).networkBalance, "8.00")
        XCTAssertEqual(WidgetSnapshot(network: NetworkFee(amount: "9.00", campus: "N001", readAt: now), usage: new).networkBalance, "9.00")
    }

    func testArrangesHomeCards() {
        XCTAssertEqual(HomeCard.rows([.today, .balance, .exams, .network, .sports]), [[.today], [.balance, .exams], [.network], [.sports]])
        XCTAssertEqual(HomeCard.rows([.balance, .network, .exams]), [[.balance], [.network], [.exams]])
        XCTAssertEqual(HomeCard.columns([.balance, .today, .exams]), [[[.today]], [[.balance, .exams]]])
        XCTAssertEqual(HomeCard.columns([.network, .sports, .services]), [[[.network], [.services]], [[.sports]]])
        XCTAssertEqual(HomeCard.columns([.today]), [[[.today]]]); XCTAssertEqual(HomeCard.columns([]), [])
        XCTAssertEqual(HomeCard.parse(nil), HomeCard.allCases); XCTAssertEqual(HomeCard.parse(["sports", "gone", "sports", "today"]), [.sports, .today]); XCTAssertEqual(HomeCard.parse([]), [])
    }

    // MARK: 进网络自助

    /// 假的网络自助：先过统一入口拿到 Cookie，才肯给流量。
    private final class FakeHelp: HTTPTransport, @unchecked Sendable {
        var asksForm = false, alive = true, log: [String] = []
        private let school = FakeSchool()

        func send(_ r: HTTPRequest) async throws -> HTTPResponse {
            if r.url.host == "service.m.dlut.edu.cn" { return try await school.send(r) }
            let cookies = r.headers["Cookie"] ?? "", path = r.url.path
            log.append("\(r.method) \(path)")
            func reply(_ status: Int, _ body: String = "", to: String? = nil, cookie: String? = nil) -> HTTPResponse {
                let set = cookie.map { [StoredCookie(name: "laravel", value: $0, domain: "lightapp.m.dlut.edu.cn", hostOnly: true, path: "/", expires: Date().addingTimeInterval(9999))] } ?? []
                return HTTPResponse(status: status, body: body, url: r.url, location: to, setCookies: set)
            }
            switch (r.url.host, path) {
            case ("api.m.dlut.edu.cn", "/oauth/authorize"):
                guard cookies.contains("whistlekey=SK") else { return reply(200, "<p>请登录</p>") }
                if asksForm, r.method == "GET" { return reply(200, #"<form><input name="schoolcode" value="dlut"><input name="ssokey" value="K1"></form>"#) }
                if asksForm { XCTAssertTrue(r.body?.contains("ssokey=K1") == true) }
                return reply(302, to: "https://lightapp.m.dlut.edu.cn/check/nethelp?code=C1&state=dlut")
            case (_, "/check/nethelp"): return reply(302, to: "/nethelp", cookie: "L1")
            case (_, "/nethelp"): return reply(200, "<div id=root></div>")
            case (_, "/api/nethelp/internetselfhelpdata/getUserInfoByAccount"):
                XCTAssertEqual(r.url.query, "stu_code=S")
                guard cookies.contains("laravel=L1"), alive else { alive = true; return reply(200, #"{"errcode":401,"errmsg":"no login"}"#) }
                return reply(200, #"{"errcode":0,"errmsg":"","data":{"id":1,"jsonrpc":"2.0","result":{"usedTraffic":51200,"dynamicUsedFlow":51200.00,"dynamicFreeFlow":153600,"fee":12.30,"dynamicRemainFlow":102400.00}}}"#)
            default: return reply(404)
            }
        }
    }

    func testReadsUsage() async throws {
        for asksForm in [false, true] {
            let help = FakeHelp(); help.asksForm = asksForm
            let client = SchoolClient(transport: help, store: MemoryStore(), encryptor: FakeEncryptor(),
                                      device: DeviceProfile(clientID: "C", systemVersion: "27.3", model: "iPhone"), cardCipher: ReversingCipher())
            _ = try await client.login(studentNumber: "S", password: "pw", remember: false)
            let usage = try await client.networkUsage()
            XCTAssertEqual(usage.leftGB, 100); XCTAssertEqual(usage.balance, "12.3")
            // 第二次不用再过入口；登录状态过期了会自己重新进。
            let count = help.log.count
            _ = try await client.networkUsage()
            XCTAssertEqual(help.log.count, count + 1)
            help.alive = false
            _ = try await client.networkUsage()
            XCTAssertEqual(help.log.suffix(4), ["\(asksForm ? "POST" : "GET") /oauth/authorize", "GET /check/nethelp", "GET /nethelp", "GET /api/nethelp/internetselfhelpdata/getUserInfoByAccount"])
        }
    }
}
