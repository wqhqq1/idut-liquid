import XCTest
@testable import Core

/// 应用开久了、小组件在后台更新时，登录状态要能自己续下去。
final class RenewalTests: XCTestCase {
    let school = FakeSchool(), store = MemoryStore(), clock = Clock()

    func make(clientID: String = "C") -> SchoolClient {
        let clock = self.clock
        return SchoolClient(transport: school, store: store, encryptor: FakeEncryptor(),
                            device: DeviceProfile(clientID: clientID, systemVersion: "27.3", model: "iPhone"),
                            cardCipher: ReversingCipher(), now: { clock.now })
    }

    private func session(_ number: String = "S", skey: String, at skeyDate: Date, tickets: String, at ticketDate: Date, signedIn: Date?) -> SchoolSession {
        SchoolSession(skey: skey, skeySavedAt: skeyDate, skeyHours: 7, tickets: tickets, ticketsSavedAt: ticketDate,
                      renewToken: "P-" + tickets, studentNumber: number, signedInAt: signedIn)
    }

    func testMergingKeepsTheNewerHalfOfEach() {
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        let app = session(skey: "old", at: day, tickets: "new", at: day + 60, signedIn: day)
        let widget = session(skey: "new", at: day + 90, tickets: "old", at: day, signedIn: day)
        for merged in [app.merging(widget), widget.merging(app)] {
            XCTAssertEqual(merged.skey, "new"); XCTAssertEqual(merged.tickets, "new"); XCTAssertEqual(merged.renewToken, "P-new")
        }
        // 重新登录过的整份都用新的，哪怕旧的那份后来又续过。
        let fresh = session(skey: "fresh", at: day + 50, tickets: "fresh", at: day + 50, signedIn: day + 50)
        XCTAssertEqual(widget.merging(fresh), fresh); XCTAssertEqual(fresh.merging(widget), fresh)
        // 换了人就不合。
        let other = session("T", skey: "other", at: day + 99, tickets: "other", at: day + 99, signedIn: day + 99)
        XCTAssertEqual(app.merging(other), app)
    }

    func testDueWhenItWouldExpireBeforeTheNextChance() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let saved = session(skey: "a", at: now - 2 * 3600, tickets: #"[{"name":"CASTGC","value":"x","expires":28800}]"#, at: now - 2 * 3600, signedIn: now)
        XCTAssertFalse(saved.skeyRefreshDue(at: now)); XCTAssertFalse(saved.ticketRefreshDue(at: now))
        XCTAssertFalse(saved.skeyRefreshDue(at: now, before: now + 1200))
        // 夜里六个小时不更新，七小时有效期的撑不到早上。
        XCTAssertTrue(saved.skeyRefreshDue(at: now, before: now + 6 * 3600))
        XCTAssertTrue(saved.ticketRefreshDue(at: now, before: now + 6 * 3600))
    }

    func testWidgetKeepsLoginAliveForTheApp() async throws {
        let app = make()
        _ = try await app.login(studentNumber: "S", password: "pw", remember: false)
        clock.now += 4.1 * 3600; school.ticketAlive = false
        let widget = make(clientID: "")
        _ = await widget.restore()
        await widget.keepAlive(until: clock.now + 1200)
        XCTAssertEqual(store.session?.skey, "SK2")
        XCTAssertTrue(store.session?.tickets?.contains("TGT-2") ?? false)
        let count = school.log.count
        await app.prepareForWeb()
        XCTAssertEqual(school.log.count, count, "小组件续好了，应用不用再续")
        let tickets = await app.webCookies().filter { $0.name == "CASTGC" }.map(\.value)
        XCTAssertEqual(tickets, ["TGT-2"])
    }

    func testWidgetSignsInWithSavedPassword() async throws {
        let app = make()
        _ = try await app.login(studentNumber: "S", password: "pw", remember: true)
        XCTAssertEqual(store.credentials?.clientID, "C")
        school.verifyAlive = false; clock.now += 20 * 3600
        let widget = make(clientID: "")
        _ = await widget.restore()
        let balance = try await widget.cardBalance()
        XCTAssertEqual(balance.amount, "23.40")
        XCTAssertEqual(store.session?.signedInAt, clock.now)
        XCTAssertEqual(store.credentials?.clientID, "C", "小组件不改设备标识")
        // 应用拿到的是小组件登录好的那份，不再登录一遍。
        let signIns = school.log.filter { $0.contains("whistlenew") }.count
        let isIn = await app.signInAgain()
        XCTAssertTrue(isIn)
        XCTAssertEqual(school.log.filter { $0.contains("whistlenew") }.count, signIns)
    }

    func testCaptchaPausesInsteadOfTryingForever() async throws {
        let client = make()
        _ = try await client.login(studentNumber: "S", password: "pw", remember: true)
        school.captchaNeeded = true; clock.now += 3600
        let first = await client.signInAgain()
        XCTAssertFalse(first)
        XCTAssertEqual(store.credentials?.password, "pw", "要验证码不等于密码不对")
        XCTAssertFalse(SchoolClient.canSignInAgain(store, at: clock.now))
        let count = school.log.count
        clock.now += 1200
        _ = await client.signInAgain()
        XCTAssertEqual(school.log.count, count, "停着的时候不去试")
        clock.now += 3600
        _ = await client.signInAgain()
        XCTAssertEqual(store.credentials?.refusals, 2)
        XCTAssertEqual(store.credentials?.pausedUntil, clock.now + 7200)
        school.captchaNeeded = false; clock.now += 7201
        let last = await client.signInAgain()
        XCTAssertTrue(last)
        XCTAssertNil(store.credentials?.refusals); XCTAssertNil(store.credentials?.pausedUntil)
    }

    func testPauseStopsGrowingAtHalfADay() {
        var saved = Credentials(studentNumber: "S", password: "p")
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var hours: [Double] = []
        for _ in 0..<7 { saved.pause(at: now); hours.append((saved.pausedUntil ?? now).timeIntervalSince(now) / 3600) }
        XCTAssertEqual(hours, [1, 2, 4, 8, 12, 12, 12])
    }

    func testOldSavedDataStillReads() throws {
        let saved = try JSONDecoder().decode(Credentials.self, from: Data(#"{"studentNumber":"S","password":"p"}"#.utf8))
        XCTAssertTrue(saved.canTry(at: Date()))
        let old = #"{"skey":"a","skeySavedAt":10,"skeyHours":7,"studentNumber":"S"}"#
        XCTAssertNil(try JSONDecoder().decode(SchoolSession.self, from: Data(old.utf8)).signedInAt)
    }

    func testRetiredCookiesFromPagesAreNotTakenBack() async throws {
        let client = make()
        _ = try await client.login(studentNumber: "S", password: "pw", remember: false)
        let page = await client.webCookies()
        clock.now += 4.1 * 3600
        await client.renewKeyIfNeeded()
        // 页面是续期之前打开的，关掉时手里还是旧的。
        await client.absorb(page)
        let keys = await client.webCookies().filter { $0.name == "whistlekey" }.map(\.value)
        XCTAssertEqual(keys, ["SK2"])
    }

    func testDroppingWebLeftovers() async throws {
        let client = make()
        _ = try await client.login(studentNumber: "S", password: "pw", remember: false)
        func cookie(_ name: String, _ domain: String, _ path: String = "/") -> StoredCookie {
            StoredCookie(name: name, value: name + domain, domain: domain, hostOnly: true, path: path, expires: clock.now + 9999)
        }
        await client.absorb([cookie("wengine", "webvpn.dlut.edu.cn"), cookie("CASTGC", "sso.dlut.edu.cn", "/cas"),
                             cookie("JSESSIONID", "card.m.dlut.edu.cn"), cookie("SESSION", "jxgl.dlut.edu.cn")])
        await client.dropWebLeftovers()
        let left = Set(await client.webCookies().map { "\($0.name) \($0.domain)\($0.path)" })
        XCTAssertEqual(left, ["whistlekey dlut.edu.cn/", "CASTGC sso.dlut.edu.cn/", "JSESSIONID card.m.dlut.edu.cn/"])
    }

    func testWebVisitGoesStale() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let login = session(skey: "a", at: now, tickets: "t", at: now, signedIn: now).stamp
        let renewed = session(skey: "a", at: now, tickets: "t", at: now + 5, signedIn: now).stamp
        var visit = WebVisit()
        XCTAssertFalse(visit.isStale(for: login, at: now), "还没用过的是干净的")
        visit.use(login, at: now)
        XCTAssertFalse(visit.isStale(for: login, at: now + 60))
        XCTAssertTrue(visit.isStale(for: renewed, at: now + 60))
        XCTAssertTrue(visit.isStale(for: login, at: now + 1201))
        visit.leave(at: now + 1000)
        XCTAssertFalse(visit.isStale(for: login, at: now + 1201))
    }

    func testLoginPages() throws {
        func matches(_ text: String) -> Bool { LoginPage.matches(URL(string: text)!) }
        for page in ["https://sso.dlut.edu.cn/cas/login?service=http%3A%2F%2Fx", "https://api.m.dlut.edu.cn/login?a=1",
                     "https://api.m.dlut.edu.cn/oauth/authorize?client_id=1", "http://jxgl.dlut.edu.cn/student/login?refer=x",
                     "https://webvpn.dlut.edu.cn/login", "https://webvpn.dlut.edu.cn/https/abc/cas/login?service=x"] {
            XCTAssertTrue(matches(page), page)
        }
        for page in ["https://sso.dlut.edu.cn/cas/logout", "http://jxgl.dlut.edu.cn/student/home", "https://card.m.dlut.edu.cn/homerj/openHomePage",
                     "https://webvpn.dlut.edu.cn/http/abc/login", "https://example.com/cas/login", "https://evildlut.edu.cn/cas/login"] {
            XCTAssertFalse(matches(page), page)
        }
    }

    /// WebVPN 登录好以后停在自己的首页，要接着打开原来的地址。
    func testGoesOnFromGateway() {
        let map = SchoolLinks.campusMap
        func stops(_ text: String, _ address: String = SchoolLinks.campusMap) -> [String]? { LoginPage.stops(atGateway: URL(string: text)!, to: address) }
        XCTAssertEqual(stops("https://webvpn.dlut.edu.cn/"), [map]); XCTAssertEqual(stops("https://webvpn.dlut.edu.cn/portal/#!/service"), [map])
        XCTAssertEqual(stops("https://webvpn.dlut.edu.cn/login"), [SportsPlatform.gatewayLogin, map])
        XCTAssertNil(stops(map + "/index.html")); XCTAssertNil(stops(SportsPlatform.runPage)); XCTAssertNil(stops("https://sso.dlut.edu.cn/cas/login"))
        XCTAssertNil(stops("https://webvpn.dlut.edu.cn/portal/", "https://webvpn.dlut.edu.cn/"), "本来就是要看它的首页")
        XCTAssertEqual(LoginPage.way(from: URL(string: "https://webvpn.dlut.edu.cn/login?x=1"), to: map), [SportsPlatform.gatewayLogin, map])
        XCTAssertEqual(stops("https://webvpn.dlut.edu.cn", "https://service.m.dlut.edu.cn/a?verify=V"), ["https://service.m.dlut.edu.cn/a?verify=V"])
    }

    func testWayBackFromLoginPage() {
        let address = "http://jxgl.dlut.edu.cn/student/for-std/grade/sheet"
        let sso = "https://sso.dlut.edu.cn/cas/login?service=http%3A%2F%2Flib.dlut.edu.cn%2Fdeep"
        XCTAssertEqual(LoginPage.way(from: URL(string: sso), to: address), [sso], "回到原来要去的那一页")
        XCTAssertEqual(LoginPage.way(from: URL(string: "https://sso.dlut.edu.cn/cas/login"), to: address), [address])
        XCTAssertEqual(LoginPage.way(from: URL(string: "http://jxgl.dlut.edu.cn/student/login"), to: address), [SchoolLinks.academicLogin, address])
        XCTAssertEqual(LoginPage.way(from: nil, to: address), [address])
    }
}
