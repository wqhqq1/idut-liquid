import XCTest
@testable import Core

/// 假的 WebVPN 和体育平台，接在假学校后面。令牌可以直接写在跳转的网址里，也可以要再问一次接口。
final class FakeCampus: HTTPTransport, @unchecked Sendable {
    let school = FakeSchool()
    var gatewayPass = "V1", token = "TOKEN-0001"
    var tokenInAddress = true
    var knowsVerify = true
    var asked: [String] = []

    private func reply(_ r: HTTPRequest, _ body: String, _ cookies: [StoredCookie] = []) -> HTTPResponse {
        HTTPResponse(status: 200, body: body, url: r.url, location: nil, setCookies: cookies)
    }
    private func jump(_ r: HTTPRequest, _ to: String, _ cookies: [StoredCookie] = []) -> HTTPResponse {
        HTTPResponse(status: 302, body: "", url: r.url, location: to, setCookies: cookies)
    }

    func send(_ r: HTTPRequest) async throws -> HTTPResponse {
        let text = r.url.absoluteString, cookies = r.headers["Cookie"] ?? "", path = r.url.path
        asked.append("\(r.method) \(r.url.host ?? "")\(path.replacingOccurrences(of: URL(string: SportsPlatform.tunnel)!.path, with: "~"))")
        if r.url.host == "sso.dlut.edu.cn", text.contains("webvpn") {
            guard school.ticketAlive, cookies.contains("CASTGC=\(school.validTicket)") else { return reply(r, "<title>统一身份认证</title>") }
            return jump(r, SportsPlatform.gatewayLogin + "&ticket=ST-9")
        }
        guard r.url.host == "webvpn.dlut.edu.cn" else { return try await school.send(r) }
        if path == "/login" {
            guard text.contains("ticket=ST-9") else { return jump(r, "https://sso.dlut.edu.cn/cas/login?service=webvpn") }
            let cookie = StoredCookie(name: "wengine", value: gatewayPass, domain: "webvpn.dlut.edu.cn", hostOnly: true, path: "/", expires: Date().addingTimeInterval(9999))
            return jump(r, "/", [cookie])
        }
        guard cookies.contains("wengine=\(gatewayPass)") else { return jump(r, "/login") }
        if path.hasSuffix("/cas/mobileCheckJump") {
            guard knowsVerify, text.contains("verify=VF") else { return reply(r, "未登录") }
            let query = tokenInAddress ? "token=\(token)&userId=77" : "code=C-1"
            // 真的入口会跳回校内地址，校外打不开。
            return reply(r, "<script>window.location.href = 'http://202.118.65.138:8081/mobilenew/#/newLogin?\(query)&amp;x=1';</script>")
        }
        if path.hasSuffix("/sys/mobileLogin") {
            let body = JSON(text: r.body ?? "")
            let isRight = body?["code"].string == "C-1" && body?["sign"].string == SportsPlatform.sign(["code": "C-1", "type": "2"])
            return reply(r, isRight ? #"{"status":"PASS","data":{"userInfo":{"tokenMobile":"\#(token)"}}}"# : #"{"status":"FAIL"}"#)
        }
        if path.hasSuffix(SportsPlatform.results) {
            guard r.headers["Authorization"] == "Bearer " + token else { return reply(r, #"{"status":"FAIL"}"#) }
            return reply(r, #"{"status":"PASS","dataList":[{"enduranceNum":"21"}]}"#)
        }
        return reply(r, "<html></html>")
    }
}

final class SportsLoginTests: XCTestCase {
    let entry = SchoolService(id: "9", name: "体质健康", summary: "", url: "http://202.118.65.138:8081/cas/mobileCheckJump", kind: "websso")
    let now = Date()

    private func client(_ campus: FakeCampus, _ store: MemoryStore = MemoryStore()) async throws -> SchoolClient {
        let client = SchoolClient(transport: campus, store: store, encryptor: FakeEncryptor(),
                                  device: DeviceProfile(clientID: "C", systemVersion: "27.3", model: "iPhone"), cardCipher: ReversingCipher())
        _ = try await client.login(studentNumber: "20230001", password: "pw", remember: true)
        return client
    }

    private func pass(_ recipe: SportsRecipe? = nil, token: String = "TOKEN-0001") -> SportsPass {
        SportsPass(base: SportsPlatform.tunnel + "/", headers: ["Authorization": "Bearer " + token], userID: "77", cookie: "wengine=V0", entry: entry, recipe: recipe)
    }

    /// 多数时候只是 WebVPN 的登录过期了，换掉它就能接着用原来的令牌。
    func testRenewsOnlyGateway() async throws {
        let campus = FakeCampus(), client = try await client(campus)
        var old = pass(); old.failures = 2; old.pausedUntil = now
        let found = try await client.renewSports(old, required: 30)
        XCTAssertEqual(found.count.done, 21); XCTAssertTrue(found.pass.cookie.contains("wengine=V1")); XCTAssertFalse(found.pass.cookie.contains("V0"))
        XCTAssertNil(found.pass.failures); XCTAssertNil(found.pass.pausedUntil)
        XCTAssertFalse(campus.asked.contains { $0.contains("mobileCheckJump") })
    }

    /// 统一认证的票据也过期时，用存着的密码登录。
    func testSignsInWithPasswordWhenTicketsDied() async throws {
        let campus = FakeCampus(), client = try await client(campus)
        campus.school.ticketAlive = false; campus.school.renewable = false
        let found = try await client.renewSports(pass(), required: nil)
        XCTAssertEqual(found.count.done, 21)
    }

    /// 平台的令牌也过期了，从学校的入口再进一次，新令牌写在跳转的网址里。
    func testTakesNewTokenFromAddress() async throws {
        let campus = FakeCampus(), client = try await client(campus)
        campus.token = "TOKEN-0002"
        let guessed = try await client.renewSports(pass(), required: nil)
        XCTAssertEqual(guessed.pass.headers, ["Authorization": "Bearer TOKEN-0002"]); XCTAssertEqual(guessed.count.done, 21)

        campus.token = "TOKEN-0003"
        let recipe = SportsRecipe(call: nil, tokens: [.init(header: "Authorization", prefix: "Bearer ", name: "token")])
        let known = try await client.renewSports(pass(recipe), required: nil)
        XCTAssertEqual(known.pass.headers, ["Authorization": "Bearer TOKEN-0003"])
    }

    /// 令牌要问接口才有：先从一次网页登录里学会，再照着走。
    func testLearnsCallAndRepeatsIt() async throws {
        let campus = FakeCampus(), client = try await client(campus)
        campus.tokenInAddress = false
        let page = URL(string: SportsPlatform.tunnel + "/mobilenew/#/newLogin?code=OLD-CODE&x=1")!
        let login = SportsPlatform.tunnel + "/mobile/sys/mobileLogin"
        let body = JSON.encode(["code": "OLD-CODE", "type": "2", "sign": SportsPlatform.sign(["code": "OLD-CODE", "type": "2"])])!
        let calls = [
            SportsCall(address: login + "Config", method: "POST", body: "", reply: #"{"status":"PASS"}"#, hasToken: false),
            SportsCall(address: login, method: "post", body: body, reply: #"{"data":{"userInfo":{"tokenMobile":"TOKEN-0001"}}}"#, hasToken: false),
            SportsCall(address: login + "Info", method: "GET", body: "", reply: #"{"token":"TOKEN-0001"}"#, hasToken: true)
        ]
        let recipe = SportsRecipe.learn(
            pages: [page], calls: calls, headers: ["Authorization": "Bearer TOKEN-0001"], userID: "77", studentNumber: "20230001", now: now
        )
        XCTAssertEqual(recipe?.call, .init(address: login, isPost: true, isJSON: true, fields: ["code": .visited("code"), "type": .fixed("2"), "sign": .sign]))
        XCTAssertEqual(recipe?.tokens, [.init(header: "Authorization", prefix: "Bearer ", name: "tokenMobile")])

        campus.token = "TOKEN-0004"
        let found = try await client.renewSports(pass(recipe), required: nil)
        XCTAssertEqual(found.pass.headers, ["Authorization": "Bearer TOKEN-0004"]); XCTAssertEqual(found.count.done, 21)
        // 存进钥匙串再读出来还是一样。
        XCTAssertEqual(try JSONDecoder().decode(SportsPass.self, from: JSONEncoder().encode(found.pass)), found.pass)
    }

    func testLearnsAddressAndKnowsOtherValues() {
        let page = URL(string: SportsPlatform.tunnel + "/mobilenew/#/index?userId=77&token=ABCDEFGH12")!
        let direct = SportsRecipe.learn(pages: [page], calls: [], headers: ["token": "ABCDEFGH12"], userID: "77", studentNumber: "1", now: now)
        XCTAssertEqual(direct, SportsRecipe(call: nil, tokens: [.init(header: "token", prefix: "", name: "token")]))
        XCTAssertNil(SportsRecipe.learn(pages: [], calls: [], headers: ["token": "ABCDEFGH12"], userID: "77", studentNumber: "1", now: now))

        let clock = String(Int(now.timeIntervalSince1970 * 1000))
        let call = SportsCall(address: "https://a.cn/x?u=20230001&t=\(clock)&id=77&k=v", method: "GET", body: "", reply: #"[{"a":[{"jwt":"ABCDEFGH12"}]}]"#, hasToken: false)
        let recipe = SportsRecipe.learn(pages: [], calls: [call], headers: ["token": "ABCDEFGH12"], userID: "77", studentNumber: "20230001", now: now)
        XCTAssertEqual(recipe?.call?.fields, ["u": .studentNumber, "t": .clock, "id": .userID, "k": .fixed("v")])
        let request = SportsRecipe.request(recipe!.call!, pages: [], userID: "78", studentNumber: "20230002", now: Date(timeIntervalSince1970: 5))
        XCTAssertEqual(request?.address, "https://a.cn/x?id=78&k=v&t=5000&u=20230002"); XCTAssertNil(request?.post)
    }

    /// 登不上时说清楚卡在哪，歇的时间一次比一次长。
    func testReportsWhereItStoppedAndPauses() async throws {
        let campus = FakeCampus(), client = try await client(campus)
        func reason(_ pass: SportsPass) async -> String? {
            do { _ = try await client.renewSports(pass, required: nil); return nil } catch { return SchoolError.describe(error) }
        }
        campus.token = "TOKEN-0002"; campus.tokenInAddress = false
        let unknown = await reason(pass()); XCTAssertEqual(unknown, "还不知道体育平台的令牌从哪来")
        campus.knowsVerify = false
        let lost = await reason(pass()); XCTAssertEqual(lost, "学校的入口没把人带到体育平台")

        let once = pass().paused(at: now)
        XCTAssertFalse(once.canRenew(at: now + 1790)); XCTAssertTrue(once.canRenew(at: now + 1800))
        let often = (0..<9).reduce(once) { pass, _ in pass.paused(at: now) }
        XCTAssertFalse(often.canRenew(at: now + 11 * 3600)); XCTAssertTrue(often.canRenew(at: now + 12 * 3600))
        XCTAssertTrue(often.renewed.canRenew(at: now))
    }

    func testFindsJumpsWrittenInPages() {
        XCTAssertEqual(SportsRecipe.scriptedJump(in: #"<script>location.replace("/a?x=1&amp;y=2")</script>"#), "/a?x=1&y=2")
        XCTAssertEqual(SportsRecipe.scriptedJump(in: #"<meta http-equiv="refresh" content="0;url=https://a.cn/b">"#), "https://a.cn/b")
        XCTAssertNil(SportsRecipe.scriptedJump(in: "<html>location</html>"))
    }
}
