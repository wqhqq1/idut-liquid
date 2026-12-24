import XCTest
@testable import Core

/// 学校的请求出错时，先续上登录再试一次，还不行才报错。
final class RetryTests: XCTestCase {
    private final class Clock: @unchecked Sendable { var now = Fixture.date(2026, 12, 23, 14, 0) }

    /// 记下登录学校、进卡系统和问付款结果各几次。
    private final class Tally { var logins = 0, entries = 0, asks = 0 }

    private let card = FakeCard(), clock = Clock(), tally = Tally()
    private let path = "/virtualcard/queryOrderStatus"
    private let fine = #"{"success":true,"resultData":{"ok":1}}"#
    private let stale = #"{"success":false,"message":"openid无效"}"#

    /// `answer` 决定这个接口怎么回，参数是到目前为止登录过几次、进过几次卡系统。
    private func client(remember: Bool = true, _ answer: @escaping (Tally, HTTPRequest) throws -> HTTPResponse?) async throws -> SchoolClient {
        card.intercept = { [tally, path] r in
            if r.body?.contains("userLoginCas") == true || r.url.query?.contains("userLoginCas") == true { tally.logins += 1 }
            if r.url.path == "/homerj/openHomePage" { tally.entries += 1 }
            guard r.url.path == path else { return nil }
            tally.asks += 1
            return try answer(tally, r)
        }
        let client = SchoolClient(transport: card, store: MemoryStore(), encryptor: FakeEncryptor(), device: DeviceProfile(clientID: "C", systemVersion: "27.3", model: "iPhone"),
                                  cardCipher: ReversingCipher(), now: { [clock] in clock.now })
        _ = try await client.login(studentNumber: "S", password: "pw", remember: remember)
        XCTAssertEqual(tally.logins, 1)
        return client
    }

    private func pass(minutes: Double) { clock.now += minutes * 60 }

    private func failure(_ work: () async throws -> some Any) async -> SchoolError? {
        do { _ = try await work(); XCTFail("该出错"); return nil } catch { return error as? SchoolError }
    }

    func testEntersCardAgainWhenOpenIDIsRefused() async throws {
        // 学校正常回话，只说“openid无效”。重新进一次就好，不用登录学校。
        let client = try await client { [card, fine, stale] in card.sealed($1, $0.entries < 2 ? stale : fine) }
        _ = try await client.cardTrades(from: clock.now, to: clock.now)
        pass(minutes: 1)
        let reply = try await client.askCard(path, [:])
        XCTAssertEqual(reply["ok"].int, 1)
        XCTAssertEqual([tally.logins, tally.entries, tally.asks], [1, 2, 2])
    }

    func testSignsInAgainWhenEnteringIsNotEnough() async throws {
        let client = try await client { [card, fine, stale] in card.sealed($1, $0.logins < 2 ? stale : fine) }
        let reply = try await client.askCard(path, [:])
        XCTAssertEqual(reply["ok"].int, 1)
        XCTAssertEqual([tally.logins, tally.entries, tally.asks], [2, 3, 3])
    }

    func testGivesUpAndRestsWhenNothingHelps() async throws {
        let client = try await client { [card, stale] in card.sealed($1, stale) }
        let first = await failure { try await client.askCard(self.path, [:]) }
        XCTAssertEqual(first, .needLogin("玉兰卡登录已过期，请重新登录（openid无效）"))
        XCTAssertEqual([tally.logins, tally.asks], [2, 3])
        // 三分钟内不再反复登录，过后再试。
        _ = await failure { try await client.askCard(self.path, [:]) }
        XCTAssertEqual([tally.logins, tally.asks], [2, 4])
        pass(minutes: 3)
        _ = await failure { try await client.askCard(self.path, [:]) }
        XCTAssertEqual([tally.logins, tally.asks], [3, 7])
    }

    func testDoesNotSignInForOrdinaryRefusals() async throws {
        let client = try await client { [card] in card.sealed($1, #"{"success":false,"message":"没有查到房间"}"#) }
        let fresh = await failure { try await client.askCard(self.path, [:]) }
        XCTAssertEqual(fresh, .refused("没有查到房间"))
        XCTAssertEqual([tally.logins, tally.entries, tally.asks], [1, 1, 1])
        // 开了很久以后，重新进一次卡系统再问，但不登录学校。
        pass(minutes: 60)
        _ = await failure { try await client.askCard(self.path, [:]) }
        XCTAssertEqual([tally.logins, tally.entries, tally.asks], [1, 2, 3])
    }

    func testSignsInAgainForServerErrorsButNotTooOften() async throws {
        let client = try await client { tally, r in HTTPResponse(status: 500, body: "", url: r.url, location: nil) }
        let early = await failure { try await client.askCard(self.path, [:]) }
        guard case .unavailable = early else { return XCTFail("\(String(describing: early))") }
        XCTAssertEqual([tally.logins, tally.asks], [1, 1])
        pass(minutes: 40)
        _ = await failure { try await client.askCard(self.path, [:]) }
        XCTAssertEqual([tally.logins, tally.asks], [2, 4])
        pass(minutes: 20)
        _ = await failure { try await client.askCard(self.path, [:]) }
        XCTAssertEqual(tally.logins, 2)
    }

    func testReadsPagesAgain() async throws {
        let page = #"<input id="openid" value="OPEN/ID+1="><img id="qrcode" src="data:image/png;base64,aGVsbG8="><input id="code" value="C1">"#
        card.pages["/virtualcard/openVirtualcard"] = page
        let client = try await client { _, _ in nil }
        card.pages["/virtualcard/openVirtualcard"] = #"<input id="openid" value="OPEN/ID+1="><p>openid无效</p>"#
        let error = await failure { try await client.payCode() }
        guard case .needLogin = error else { return XCTFail("\(String(describing: error))") }
        XCTAssertEqual([tally.logins, tally.entries], [2, 3])
        pass(minutes: 5)
        card.pages["/virtualcard/openVirtualcard"] = page
        let code = try await client.payCode()
        XCTAssertEqual(code.id, "C1")
    }

    func testPaymentUsesAFreshPass() async throws {
        let client = try await client { [card, fine, stale] in card.sealed($1, $0.entries < 2 ? stale : fine) }
        let refused = await failure { try await client.askCardOnce(self.path, [:]) }
        guard case .refused(let text) = refused else { return XCTFail("\(String(describing: refused))") }
        XCTAssertTrue(text.contains("再试一次")); XCTAssertEqual(tally.asks, 1, "扣钱的请求不自动重发")
        let paid = try await client.askCardOnce(path, [:])
        XCTAssertEqual(paid?["ok"].int, 1); XCTAssertEqual([tally.logins, tally.entries, tally.asks], [1, 2, 2])
        // 放久了的通行证，发之前先换。
        pass(minutes: 11)
        _ = try await client.askCardOnce(path, [:])
        XCTAssertEqual([tally.entries, tally.asks], [3, 3])
    }

    func testPaymentIsNeverRepeated() async throws {
        var answers: [(HTTPRequest) throws -> HTTPResponse] = [
            { HTTPResponse(status: 500, body: "", url: $0.url, location: nil) },
            { HTTPResponse(status: 200, body: "<html>登录</html>", url: $0.url, location: nil) },
            { _ in throw SchoolError.network("超时") }
        ]
        let client = try await client { try answers.removeFirst()($1) }
        for count in 1...3 {
            pass(minutes: 60)
            let reply = try await client.askCardOnce(path, [:])
            XCTAssertNil(reply)
            XCTAssertEqual(tally.asks, count)
        }
        answers = [{ [card] in card.sealed($0, #"{"success":false,"message":"余额不足"}"#) }]
        let error = await failure { try await client.askCardOnce(self.path, [:]) }
        XCTAssertEqual(error, .refused("余额不足"))
        XCTAssertEqual([tally.logins, tally.asks], [1, 4])
    }

    func testLeavesNetworkErrorsAlone() async throws {
        let client = try await client { _, _ in throw SchoolError.network(SchoolError.offline) }
        pass(minutes: 60)
        let error = await failure { try await client.askCard(self.path, [:]) }
        XCTAssertEqual(error, .network(SchoolError.offline))
        XCTAssertEqual([tally.logins, tally.asks], [1, 1])
    }

    func testBalanceSignsInAgainAfterAnOddReply() async throws {
        let client = try await client { _, _ in nil }
        let usual = card.intercept, tally = tally
        card.intercept = { r in
            if r.url.host == "lightapp.m.dlut.edu.cn", tally.logins < 2 { return HTTPResponse(status: 200, body: "<html>", url: r.url, location: nil) }
            return try usual?(r)
        }
        pass(minutes: 45)
        let balance = try await client.cardBalance()
        XCTAssertEqual(balance.amount, "23.40"); XCTAssertEqual(tally.logins, 2)
    }

    func testTellsLoginProblemsFromOthers() {
        for text in ["openid无效", "无效的openId", "请先登录", "登录已过期", "会话超时", "token expired"] { XCTAssertTrue(SchoolError.soundsLikeLogin(text), text) }
        for text in ["余额不足", "今日已达上限", "不在缴费期间", "没有查到房间", "成功", "登录成功"] { XCTAssertFalse(SchoolError.soundsLikeLogin(text), text) }
    }

    // MARK: 别误报登录过期

    func testOfflineIsNotAnExpiredLogin() async throws {
        // 登录真的过期了，可重新登录时没有网络。应当说没有网络，有网后马上就能好。
        var isOffline = true
        let client = try await client { [card, fine, stale] in card.sealed($1, $0.logins < 2 ? stale : fine) }
        let answer = card.intercept
        card.intercept = { r in
            if isOffline, r.url.query?.contains("userLoginCas") == true { throw SchoolError.network(SchoolError.offline) }
            return try answer?(r)
        }
        let error = await failure { try await client.askCard(self.path, [:]) }
        XCTAssertEqual(error, .network(SchoolError.offline))
        isOffline = false
        let reply = try await client.askCard(path, [:])
        XCTAssertEqual(reply["ok"].int, 1); XCTAssertEqual(tally.logins, 2)
    }

    func testBrokenServerIsNotAnExpiredLogin() async throws {
        // 登录接口回的是校园网认证页之类的网页，不是密码的问题。
        let client = try await client { [card, stale] in card.sealed($1, stale) }
        let answer = card.intercept
        card.intercept = { r in
            if r.url.query?.contains("userLoginCas") == true { return HTTPResponse(status: 200, body: "<html>", url: r.url, location: nil) }
            return try answer?(r)
        }
        guard case .unavailable(let text) = await failure({ try await client.askCard(self.path, [:]) }) else { return XCTFail("不该说登录过期") }
        XCTAssertFalse(text.contains("过期"))
    }

    func testStartsOverLikeReopeningTheApp() async throws {
        let client = try await client { [card, fine, stale] in card.sealed($1, $0.logins < 3 ? stale : fine) }
        let first = await client.session?.signedInAt
        pass(minutes: 10)
        guard case .needLogin = await failure({ try await client.askCard(self.path, [:]) }) else { return XCTFail("前两次登录学校都不认") }
        XCTAssertEqual(tally.logins, 2)
        // 读的时候已经换过登录，直接再读。
        var hasChanged = try await client.startOver(since: first)
        XCTAssertTrue(hasChanged); XCTAssertEqual(tally.logins, 2)
        // 刚登录过，不再登。
        let second = await client.session?.signedInAt
        hasChanged = try await client.startOver(since: second)
        XCTAssertFalse(hasChanged); XCTAssertEqual(tally.logins, 2)
        // 还在歇着的三分钟里，过了一分钟就可以从头来一次。
        pass(minutes: 2)
        hasChanged = try await client.startOver(since: second)
        XCTAssertTrue(hasChanged); XCTAssertEqual(tally.logins, 3)
        let reply = try await client.askCard(path, [:])
        XCTAssertEqual(reply["ok"].int, 1)
    }

    func testStartingOverNeedsASavedPassword() async throws {
        let client = try await client(remember: false) { _, _ in nil }
        pass(minutes: 10)
        let hasChanged = try await client.startOver(since: await client.session?.signedInAt)
        XCTAssertFalse(hasChanged); XCTAssertEqual(tally.logins, 1)
    }

    func testNewLoginKeepsNoOldCookies() async throws {
        let client = try await client { _, _ in nil }
        let old = StoredCookie(name: "SESSION", value: "old", domain: "jxgl.dlut.edu.cn", hostOnly: true, expires: clock.now + 86_400)
        await client.absorb([old])
        let before = await client.webCookies()
        XCTAssertTrue(before.contains { $0.value == "old" })
        pass(minutes: 10)
        let isIn = await client.signInAgain()
        XCTAssertTrue(isIn)
        await client.absorb([old])
        let after = await client.webCookies()
        XCTAssertFalse(after.contains { $0.value == "old" }); XCTAssertTrue(after.contains { $0.name == "whistlekey" })
    }

    func testWordsWhenTheAppCanSignIn() {
        let error = SchoolError.needLogin("登录已过期，请重新登录")
        XCTAssertEqual(error.message(canSignIn: true), "登录已过期，请重试")
        XCTAssertEqual(error.message(canSignIn: false), "登录已过期，请重新登录")
    }
}
