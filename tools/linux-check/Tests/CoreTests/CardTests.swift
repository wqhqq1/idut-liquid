import XCTest
@testable import Core

/// 测试流程用的假加密：和密钥逐字节异或。真正的 AES 由 EnvelopeTests 对照。
struct ReversingCipher: CardEnvelope.Cipher {
    func encrypt(_ data: Data, key: String) -> Data? { mix(data, key) }
    func decrypt(_ data: Data, key: String) -> Data? { mix(data, key) }
    private func mix(_ data: Data, _ key: String) -> Data {
        let key = Array(key.utf8)
        return Data(data.enumerated().map { $1 ^ key[$0 % key.count] })
    }
}

/// 假的卡系统：先跳登录页，提交预填的表单，再跳两次才到首页。步骤照诊断记录写，数值是编的。
final class FakeCard: HTTPTransport, @unchecked Sendable {
    let school = FakeSchool()
    var log: [String] = []
    var keyAlive = true
    var openID = "OPEN/ID+1="
    var acceptsForm = true
    let envelope = CardEnvelope(cipher: ReversingCipher())
    var asked: [[String: String]] = []
    /// 申请记录：日期和码。
    var orders: [(String, String)] = [("2026-12-21 20:01:02", "111111")]
    var orderReply: (([String: String]) -> String)?
    /// 其他网页和接口的回应，按路径给。
    var pages: [String: String] = [:]
    var replies: [String: String] = [:]
    var sent: [(path: String, body: JSON)] = []
    /// 先由它回应，返回空就照平常的来。
    var intercept: ((HTTPRequest) throws -> HTTPResponse?)?

    func sealed(_ r: HTTPRequest, _ text: String) -> HTTPResponse { reply(r, #"{"datajson":"\#(envelope.seal(text)!)"}"#) }

    private func reply(_ r: HTTPRequest, _ body: String, status: Int = 200, to: String? = nil, cookie: String? = nil) -> HTTPResponse {
        let cookies = cookie.map { [StoredCookie(name: $0, value: "1", domain: r.url.host!, hostOnly: true, expires: Date().addingTimeInterval(9999))] } ?? []
        return HTTPResponse(status: status, body: body, url: r.url, location: to, setCookies: cookies)
    }

    func send(_ r: HTTPRequest) async throws -> HTTPResponse {
        let host = r.url.host!, cookies = r.headers["Cookie"] ?? ""
        if let answer = try intercept?(r) { return answer }
        guard ["api.m.dlut.edu.cn", "card.m.dlut.edu.cn"].contains(host) else {
            let response = try await school.send(r)
            if r.url.query?.contains("userLoginCas") == true { keyAlive = true }
            return response
        }
        log.append("\(r.method) \(r.url.path)")
        XCTAssertTrue(r.headers["User-Agent"]!.contains("weishao"))
        switch (r.method, r.url.path) {
        case ("GET", "/oauth/authorize"):
            guard cookies.contains("APISESSION") else { return reply(r, "", status: 302, to: "/login?" + r.url.query!) }
            let second = r.url.query!.contains("openHomePage")
            return reply(r, "", status: 302, to: "https://card.m.dlut.edu.cn/homerj/\(second ? "openHomePage" : "openRjOAuthPage")?code=c&state=weishao")
        case ("GET", "/login"):
            let key = keyAlive && cookies.contains("whistlekey=SK") ? "k+/&amp;1=" : ""
            return reply(r, """
            <form method="post"><select name="schoolcode"><option value=""></option></select><input id="username" type="text" name="username" value="\(key)">
            <input id="password" type="password" name="password" value="\(key)"><input type="text" id="ssokey" name="ssokey" style="display: none;" value="\(key)"></form>
            """)
        case ("POST", "/login"):
            XCTAssertEqual(r.headers["Content-Type"], "application/x-www-form-urlencoded")
            XCTAssertEqual(r.body, "schoolcode=&username=k%2B%2F%261%3D&password=k%2B%2F%261%3D&ssokey=k%2B%2F%261%3D")
            guard acceptsForm else { return reply(r, "<h1>系统繁忙</h1>") }
            return reply(r, "", status: 302, to: "/oauth/authorize?" + r.url.query!, cookie: "APISESSION")
        case ("GET", "/homerj/openRjOAuthPage"):
            return reply(r, "", status: 302, to: "https://api.m.dlut.edu.cn/oauth/authorize?redirect_uri=openHomePage", cookie: "CARDSESSION")
        case ("GET", "/homerj/openHomePage"):
            return reply(r, #"<body><input id="openid" value="\#(openID)" type="hidden"></body>"#)
        case ("POST", "/bathroom/queryBoilingBathroom"), ("POST", "/bathroom/getOrderList"), ("POST", "/bathroom/orderBathroom"):
            let params = JSON(text: envelope.openBody(r.body ?? "") ?? "")?.object as? [String: String] ?? [:]
            asked.append(params)
            let list = orders.map { #"{"orderdatetime":"\#($0.0)","verificationcode":"\#($0.1)"}"# }.joined(separator: ",")
            let body = switch r.url.lastPathComponent {
            case "queryBoilingBathroom": #"{"success":true,"resultData":{"result":"000000","data":[{"bathroomcode":"9001","businessopentime":"00:30","businessclosetime":"23:50"}]}}"#
            case "getOrderList": #"{"success":true,"resultData":{"result":"000000","data":[\#(list)]}}"#
            default: orderReply!(params)
            }
            return reply(r, #"{"datajson":"\#(envelope.seal(body)!)"}"#)
        case ("POST", "/selftrade/queryCardSelfTradeList"):
            guard cookies.contains("CARDSESSION"), let text = envelope.openBody(r.body ?? ""), let params = JSON(text: text) else { return reply(r, "", status: 401) }
            guard params["openid"].string == openID, r.url.query == "openid=\(FormEncoding.encode(openID))&connect_redirect=1" else {
                return reply(r, "<html>登录</html>")
            }
            asked.append((params.object as? [String: String]) ?? [:])
            let list = """
            {"success":true,"message":"","resultData":[
              {"mername":"示例食堂","txamt":"-12.5","txdate":"2026-12-20 11:58:03","txname":"持卡人消费","update":"2026-12-20 12:05:00"},
              {"mername":"示例充值","txamt":100,"txdate":"2026-12-21 09:00:00","txname":"充值"},
              {"mername":"坏数据","txamt":"","txdate":""},
              {"mername":"示例浴室","txamt":"-1.86","txdate":"2026-12-20 21:15:30","txname":"消费"}]}
            """
            return reply(r, #"{"datajson":"\#(envelope.seal(list)!)"}"#)
        default:
            if r.method == "GET", let page = pages[r.url.path] {
                guard cookies.contains("CARDSESSION") else { return reply(r, "", status: 302, to: "https://api.m.dlut.edu.cn/login?x=1") }
                sent.append((r.url.path, JSON(["query": r.url.query ?? ""])))
                return reply(r, page)
            }
            if r.method == "POST", let body = replies[r.url.path], let text = envelope.openBody(r.body ?? ""), let params = JSON(text: text) {
                sent.append((r.url.path, params))
                return reply(r, #"{"datajson":"\#(envelope.seal(body)!)"}"#)
            }
            return reply(r, "", status: 404)
        }
    }
}

final class CardTests: XCTestCase {
    let card = FakeCard(), store = MemoryStore()

    func signedIn(remember: Bool = false, now: String? = nil) async throws -> SchoolClient {
        let fixed = now.map(day)
        let client = SchoolClient(transport: card, store: store, encryptor: FakeEncryptor(),
                                  device: DeviceProfile(clientID: "C", systemVersion: "26.2", model: "iPhone"), cardCipher: ReversingCipher(), now: { fixed ?? Date() })
        _ = try await client.login(studentNumber: "S", password: "pw", remember: remember)
        return client
    }

    private func read(_ client: SchoolClient) async throws -> [CardTrade] {
        try await client.cardTrades(from: day("2026-11-22 00:00:00"), to: day("2026-12-22 08:00:00"))
    }

    private func day(_ text: String) -> Date { CardTrade.parse(JSON([["txamt": "1", "txdate": text]]))[0].date }

    func testEntersCardOnceAndReadsTrades() async throws {
        let client = try await signedIn()
        let trades = try await read(client)
        XCTAssertEqual(trades.map(\.merchant), ["示例充值", "示例浴室", "示例食堂"])
        XCTAssertEqual(trades.map(\.amountText), ["+100.00", "-1.86", "-12.50"])
        XCTAssertEqual(trades[2].uploadedAt, day("2026-12-20 12:05:00")); XCTAssertNil(trades[0].uploadedAt)
        XCTAssertEqual(trades[2].fullTime, "2026年12月20日 周日 11:58:03")
        // 旧版本存下来的流水没有上传时间，也要能读。
        let old = try JSONDecoder().decode(CardTrade.self, from: Data(#"{"merchant":"店","cents":-1,"date":0}"#.utf8))
        XCTAssertNil(old.uploadedAt)
        XCTAssertEqual(card.asked, [["beginDate": "2026-11-22", "endDate": "2026-12-22", "tradeType": "-1", "openid": "OPEN/ID+1="]])
        _ = try await read(client)
        XCTAssertEqual(card.log.filter { $0 == "GET /homerj/openHomePage" }.count, 1)
    }

    func testEntersAgainWhenPassExpires() async throws {
        let client = try await signedIn()
        _ = try await read(client)
        card.openID = "OPEN2"
        let again = try await read(client)
        XCTAssertEqual(again.count, 3)
        XCTAssertEqual(card.log.filter { $0 == "GET /homerj/openHomePage" }.count, 2)
    }

    func testSignsInAgainWhenKeyIsRefused() async throws {
        let client = try await signedIn(remember: true)
        card.keyAlive = false
        let trades = try await read(client)
        XCTAssertEqual(trades.count, 3)
    }

    func testAsksForLoginWithoutSavedPassword() async throws {
        let client = try await signedIn()
        card.keyAlive = false
        do { _ = try await read(client); XCTFail() }
        catch { guard case .needLogin = error as? SchoolError else { return XCTFail("\(error)") } }
    }

    func testWebCanLendItsPass() async throws {
        let client = try await signedIn()
        card.acceptsForm = false
        do { _ = try await read(client); XCTFail() }
        catch { guard case .unavailable = error as? SchoolError else { return XCTFail("\(error)") } }
        await client.absorb([StoredCookie(name: "CARDSESSION", value: "1", domain: "card.m.dlut.edu.cn", hostOnly: true, expires: Date().addingTimeInterval(99))])
        await client.adoptCardPass(home: #"<input type='hidden' id='openid' value='OPEN/ID+1='>"#)
        let trades = try await read(client)
        XCTAssertEqual(trades.count, 3)
    }

    func testReadsTodaysCodeWithoutApplying() async throws {
        card.orders.insert(("2026-12-22 18:30:00", "246810"), at: 0)
        let client = try await signedIn(now: "2026-12-22 21:00:00")
        let result = try await client.waterCode()
        XCTAssertEqual(result.code.digits, "246810"); XCTAssertFalse(result.isNew)
        XCTAssertEqual(result.code.expiresAt, day("2026-12-22 23:50:00"))
        XCTAssertEqual(result.code.validityText, "23:50 前有效")
        XCTAssertEqual(result.code.minutesLeft(at: day("2026-12-22 23:40:30")), 10)
        XCTAssertFalse(card.log.contains("POST /bathroom/orderBathroom"))
        let again = try await client.todaysWaterCode()
        XCTAssertEqual(again?.digits, "246810")
    }

    func testAppliesOnlyWhenThereIsNoCodeToday() async throws {
        card.orderReply = { _ in #"{"result":"0","message":"成功","data":[{"verificationcode":"135790"}]}"# }
        let client = try await signedIn(now: "2026-12-22 21:00:00")
        let before = try await client.todaysWaterCode()
        XCTAssertNil(before)
        XCTAssertFalse(card.log.contains("POST /bathroom/orderBathroom"))
        let result = try await client.waterCode()
        XCTAssertEqual(result.code.digits, "135790"); XCTAssertTrue(result.isNew)
        XCTAssertEqual(card.asked.last, [
            "openid": "OPEN/ID+1=", "orderbegintime": "00:30", "orderendtime": "23:50", "orderdate": "2026-12-22",
            "verficationtype": "1", "validtype": "0", "bathroomcode": "9001", "usertype": "1"
        ])
        XCTAssertEqual(card.log.filter { $0 == "POST /bathroom/orderBathroom" }.count, 1)
    }

    func testReadsCodeFromEitherPlaceOrFromTheRecord() async throws {
        card.orderReply = { _ in #"{"success":true,"resultData":{"result":"0","data":[{"verificationcode":"1357"}]}}"# }
        let nested = try await signedIn(now: "2026-12-22 21:00:00").waterCode()
        XCTAssertEqual(nested.code.digits, "1357")
        card.orderReply = { [card] _ in card.orders.insert(("2026-12-22 21:00:01", "8642"), at: 0); return #"{"success":true,"resultData":null}"# }
        let recorded = try await signedIn(now: "2026-12-22 21:00:00").waterCode()
        XCTAssertEqual(recorded.code.digits, "8642")
    }

    func testSaysWhyApplyingFailed() async throws {
        card.orderReply = { _ in #"{"result":"1","message":"今日已达上限","data":[]}"# }
        do { _ = try await signedIn(now: "2026-12-22 21:00:00").waterCode(); XCTFail() }
        catch { XCTAssertEqual(error as? SchoolError, .unavailable("用水码申请失败：今日已达上限")) }
        XCTAssertEqual(card.log.filter { $0 == "POST /bathroom/orderBathroom" }.count, 1)
    }

    func testExplainsClosedHoursAndUsesNoExpiredCode() async throws {
        // 今天申请过，但已经过了停用时间：不能再拿出来用。
        card.orders.insert(("2026-12-22 18:30:00", "246810"), at: 0)
        let late = "今天的用水码已于 23:50 停用，明天 00:30 起可重新申请"
        let early = "用水码 00:30 起开放申请"
        for (time, notice) in [("2026-12-22 23:50:00", late), ("2026-12-22 23:52:07", late), ("2026-12-22 00:00:00", early), ("2026-12-22 00:29:59", early)] {
            do { _ = try await signedIn(now: time).waterCode(); XCTFail(time) }
            catch { XCTAssertEqual(error as? SchoolError, .unavailable(notice)) }
        }
        XCTAssertFalse(card.log.contains("POST /bathroom/orderBathroom"))
        XCTAssertNil(Bathroom.usual.closedNotice(at: day("2026-12-22 00:30:00")))
        XCTAssertNil(Bathroom.usual.closedNotice(at: day("2026-12-22 23:49:59")))
        let code = WaterCode(digits: "246810", issuedAt: day("2026-12-22 18:30:00"), expiresAt: day("2026-12-22 23:50:00"))
        XCTAssertEqual(code.minutesLeft(at: day("2026-12-22 23:49:59")), 1)
        XCTAssertNil(code.minutesLeft(at: day("2026-12-22 23:50:00")))
        XCTAssertNil(code.minutesLeft(at: day("2026-12-22 23:52:07")))
    }

    func testEntersCardOnceForSimultaneousReads() async throws {
        let client = try await signedIn()
        async let first = read(client)
        async let second = client.todaysWaterCode()
        _ = try await (first, second)
        XCTAssertEqual(card.log.filter { $0 == "GET /homerj/openHomePage" }.count, 1)
    }

    func testRangeSplitsIntoSchoolSizedPieces() {
        let range = TradeRange(from: day("2026-12-22 23:59:00"), to: day("2026-10-01 08:00:00"))
        XCTAssertEqual(range.dayCount, 83)
        XCTAssertEqual(range.pieces.map { CardTrade.dayText($0.start) + " " + CardTrade.dayText($0.end) },
                       ["2026-11-22 2026-12-22", "2026-10-22 2026-11-21", "2026-10-01 2026-10-21"])
        XCTAssertEqual(range.pieces.reduce(0) { $0 + $1.dayCount }, 83)
        XCTAssertTrue(range.pieces.allSatisfy { $0.dayCount <= 31 })
        XCTAssertTrue(range.contains(day("2026-10-01 00:00:00"))); XCTAssertTrue(range.contains(day("2026-12-22 23:59:59")))
        XCTAssertFalse(range.contains(day("2026-09-30 23:59:59"))); XCTAssertFalse(range.contains(day("2026-12-23 00:00:00")))
        let now = day("2026-12-22 09:00:00")
        XCTAssertEqual(range.title(now: now), "10月1日至12月22日")
        let single = TradeRange(from: day("2025-12-05 10:00:00"), to: day("2025-12-05 01:00:00"))
        XCTAssertEqual(single.title(now: now), "2025年12月5日"); XCTAssertEqual(single.pieces, [single])
    }

    func testCommonPeriods() {
        func text(_ period: TradePeriod, _ now: String) -> String {
            let range = period.range(now: day(now))
            return CardTrade.dayText(range.start) + " " + CardTrade.dayText(range.end)
        }
        // 12 月 23 日是周三。
        let now = "2026-12-23 00:12:00"
        XCTAssertEqual(TradePeriod.allCases.map(\.title), ["本周", "上周", "本月", "上月", "近三月", "过去一年"])
        XCTAssertEqual(TradePeriod.allCases.map { text($0, now) }, [
            "2026-12-21 2026-12-23", "2026-12-14 2026-12-20", "2026-12-01 2026-12-23",
            "2026-11-01 2026-11-30", "2026-09-24 2026-12-23", "2025-12-24 2026-12-23"
        ])
        // 周日、跨年和月末。
        XCTAssertEqual(text(.thisWeek, "2026-12-27 23:59:00"), "2026-12-21 2026-12-27")
        XCTAssertEqual(text(.lastWeek, "2027-01-04 08:00:00"), "2026-12-28 2027-01-03")
        XCTAssertEqual(text(.lastMonth, "2027-01-01 00:00:00"), "2026-12-01 2026-12-31")
        XCTAssertEqual(text(.lastMonth, "2027-03-31 12:00:00"), "2027-02-01 2027-02-28")
        XCTAssertEqual(TradePeriod.lastWeek.range(now: day(now)).title(now: day(now)), "上周")
        XCTAssertTrue(TradePeriod.allCases.allSatisfy { $0.range(now: day(now)).pieces.allSatisfy { $0.dayCount <= 31 } })
    }

    func testPastYearIncludesTodayAndSplitsWithoutGaps() {
        for (end, start, count) in [
            ("2026-12-31", "2026-01-01", 365),
            ("2028-02-29", "2027-03-01", 366),
            ("2029-02-28", "2028-02-29", 366),
            ("2029-03-01", "2028-03-02", 365)
        ] {
            let now = day(end + " 23:59:59")
            let range = TradePeriod.pastYear.range(now: now)
            XCTAssertEqual(range.title(now: now), "过去一年")
            XCTAssertEqual(CardTrade.dayText(range.start), start)
            XCTAssertEqual(CardTrade.dayText(range.end), end)
            XCTAssertEqual(range.dayCount, count)
            XCTAssertLessThanOrEqual(range.dayCount, TradeRange.longestDays)
            let pieces = range.pieces
            XCTAssertEqual(pieces.first?.end, range.end)
            XCTAssertEqual(pieces.last?.start, range.start)
            XCTAssertTrue(pieces.allSatisfy { (1...31).contains($0.dayCount) })
            for (newer, older) in zip(pieces, pieces.dropFirst()) {
                XCTAssertEqual(SchoolCalendar.days(from: older.end, to: newer.start), 1)
            }
        }
    }

    func testSpendingBelongsToTheDayItWasRead() {
        let trades = CardTrade.parse(JSON([
            ["txamt": "-6.5", "txdate": "2026-12-22 07:42:00"], ["txamt": "-14.8", "txdate": "2026-12-22 11:56:00"],
            ["txamt": "100", "txdate": "2026-12-22 12:00:00"], ["txamt": "-9", "txdate": "2026-12-21 23:59:59"]
        ]))
        let read = day("2026-12-22 23:58:00")
        let log = TradeLog(trades: trades, since: day("2026-11-22 00:00:00"), until: read)
        XCTAssertEqual(log.spending, DaySpending(cents: 2130, readAt: read))
        XCTAssertEqual(log.spending?.amount(on: day("2026-12-22 23:59:59")), "¥21.30")
        XCTAssertNil(log.spending?.amount(on: day("2026-12-23 00:00:00")))
        XCTAssertNil(TradeLog(trades: trades, since: read).spending)
        XCTAssertEqual(log.adding([], since: day("2026-10-22 00:00:00")).spending, log.spending)
        XCTAssertTrue(log.covers(TradeRange(from: day("2026-11-22 10:00:00"), to: read)))
        XCTAssertFalse(log.covers(TradeRange(from: day("2026-11-21 10:00:00"), to: read)))
        XCTAssertFalse(log.covers(TradeRange(from: read, to: day("2026-12-23 10:00:00"))))
        XCTAssertEqual(log.limited(to: TradeRange(from: read, to: read)).trades.count, 3)
    }

    func testInputValues() {
        XCTAssertEqual(HTMLInput.value(of: "a", in: #"<INPUT value="1&amp;quot;" id=x name="a">"#), "1&quot;")
        XCTAssertEqual(HTMLInput.value(of: "a", in: #"<input name="a">"#), "")
        XCTAssertNil(HTMLInput.value(of: "a", in: #"<input name="b" data-value="1" placeholder="a">"#))
    }

    func testLogGroupsByDay() throws {
        let trades = [("2026-12-22 08:00:00", "-3"), ("2026-12-21 23:59:59", "-2.5"), ("2026-12-21 00:00:00", "50"), ("2026-11-30 12:00:00", "-9.99")]
            .flatMap { CardTrade.parse(JSON([["txamt": $0.1, "txdate": $0.0, "mername": "店"]])) }
        let now = day("2026-12-22 09:00:00")
        let start = TradeLog.start(before: now)
        XCTAssertEqual(CardTrade.dayText(start), "2026-11-22")
        let log = TradeLog(trades: trades, since: start)
        XCTAssertEqual(log.days.map(\.trades.count), [1, 2, 1])
        XCTAssertEqual(log.days.map(\.spent), [300, 250, 999])
        XCTAssertEqual(log.spentThisMonth(now: now), 550)
        let older = CardTrade.parse(JSON([["txamt": "-1", "txdate": "2026-11-20 10:00:00"], ["txamt": "-1", "txdate": "2026-11-25 10:00:00"]]))
        XCTAssertEqual(log.adding(older, since: day("2026-10-22 00:00:00")).trades.count, 5)
        XCTAssertEqual(CardTrade.cents("-0.29"), -29)
        XCTAssertEqual(CardTrade.cents("1,234.56"), 123_456)
        XCTAssertNil(CardTrade.cents("abc"))
        XCTAssertFalse(DemoData.trades(now: now).trades.isEmpty)
        XCTAssertTrue(DemoData.trades(now: now).trades.allSatisfy { $0.date <= now })
    }
}
