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

    private func reply(_ r: HTTPRequest, _ body: String, status: Int = 200, to: String? = nil, cookie: String? = nil) -> HTTPResponse {
        let cookies = cookie.map { [StoredCookie(name: $0, value: "1", domain: r.url.host!, hostOnly: true, expires: Date().addingTimeInterval(9999))] } ?? []
        return HTTPResponse(status: status, body: body, url: r.url, location: to, setCookies: cookies)
    }

    func send(_ r: HTTPRequest) async throws -> HTTPResponse {
        let host = r.url.host!, cookies = r.headers["Cookie"] ?? ""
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
        case ("POST", "/selftrade/queryCardSelfTradeList"):
            guard cookies.contains("CARDSESSION"), let text = envelope.openBody(r.body ?? ""), let params = JSON(text: text) else { return reply(r, "", status: 401) }
            guard params["openid"].string == openID, r.url.query == "openid=\(FormEncoding.encode(openID))&connect_redirect=1" else {
                return reply(r, "<html>登录</html>")
            }
            asked.append((params.object as? [String: String]) ?? [:])
            let list = """
            {"success":true,"message":"","resultData":[
              {"mername":"示例食堂","txamt":"-12.5","txdate":"2026-12-20 11:58:03","txname":"消费","update":"1"},
              {"mername":"示例充值","txamt":100,"txdate":"2026-12-21 09:00:00","txname":"充值"},
              {"mername":"坏数据","txamt":"","txdate":""},
              {"mername":"示例浴室","txamt":"-1.86","txdate":"2026-12-20 21:15:30","txname":"消费"}]}
            """
            return reply(r, #"{"datajson":"\#(envelope.seal(list)!)"}"#)
        default: return reply(r, "", status: 404)
        }
    }
}

final class CardTests: XCTestCase {
    let card = FakeCard(), store = MemoryStore()

    func signedIn(remember: Bool = false) async throws -> SchoolClient {
        let client = SchoolClient(transport: card, store: store, encryptor: FakeEncryptor(),
                                  device: DeviceProfile(clientID: "C", systemVersion: "26.2", model: "iPhone"), cardCipher: ReversingCipher())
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
