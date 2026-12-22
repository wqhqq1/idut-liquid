import XCTest
@testable import Core

/// 一个假的学校服务器：校验签名和 Cookie，按真实流程返回跳转、票据和数据。
/// 返回内容的字段名取自 my-dut 的解析代码，数值是编的。
final class FakeSchool: HTTPTransport, @unchecked Sendable {
    var ticketAlive = true
    var captchaNeeded = false
    var verifyAlive = true
    var log: [String] = []
    var validTicket = "TGT-1"
    var password = "enc(pw)"

    private func ok(_ url: URL, _ body: String, cookies: [StoredCookie] = []) -> HTTPResponse {
        HTTPResponse(status: 200, body: body, url: url, location: nil, setCookies: cookies)
    }
    private func redirect(_ url: URL, _ to: String, cookies: [StoredCookie] = []) -> HTTPResponse {
        HTTPResponse(status: 302, body: "", url: url, location: to, setCookies: cookies)
    }
    private func cookie(_ n: String, _ v: String, _ d: String, _ p: String = "/") -> StoredCookie {
        StoredCookie(name: n, value: v, domain: d, hostOnly: true, path: p, expires: Date().addingTimeInterval(9999))
    }

    func send(_ r: HTTPRequest) async throws -> HTTPResponse {
        let text = r.url.absoluteString, cookies = r.headers["Cookie"] ?? ""
        log.append("\(r.method) \(r.url.host ?? "")\(r.url.path)")
        if r.url.host == "service.m.dlut.edu.cn" {
            let raw = r.body ?? String(text.split(separator: "?", maxSplits: 1)[1])
            let h = r.headers
            let expected = WhistleSigner.sign(raw, timestamp: Int(h["timestamp"] ?? "") ?? 0, nonce: h["nonce"] ?? "", seed: h["a"] ?? "")
            guard h["sign"] == expected, h["version"] == "0.1.0" else { return ok(r.url, #"{"errcode":401,"errmsg":"a is empty"}"#) }
            let q = Dictionary(raw.split(separator: "&").map { p -> (String, String) in
                let kv = p.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                return (String(kv[0]), String(kv[1]).removingPercentEncoding ?? "")
            }, uniquingKeysWith: { $1 })
            switch q["a"] {
            case "userLoginCas":
                if q["password"] != password { return ok(r.url, #"{"errcode":94003,"data":{"image":"x"}}"#) }
                if captchaNeeded {
                    guard cookies.contains("PHPSESSID=S1"), q["verfiy_image_code"] == "ab12" else {
                        return ok(r.url, #"{"errcode":60061,"data":{"image":"aW1n"}}"#, cookies: [cookie("PHPSESSID", "S1", "service.m.dlut.edu.cn")])
                    }
                }
                verifyAlive = true
                ticketAlive = true
                return ok(r.url, """
                {"errcode":0,"timestamp":1766400000000,"data":{"my_info":{"skey":"SK","name":"测试","student_number":"\(q["student_number"]!)","identity":"student","user_id":42},
                "verify":"VF","pword":"PW","expires_skey":"8","tgtinfo":[{"name":"CASTGC","value":"\(validTicket)","domain":"sso.dlut.edu.cn","expires":"7200"}]}}
                """)
            case "checkCasService":
                guard q["pword"] == "PW", q["tgtinfo"]?.contains("CASTGC") == true, ticketAlive == false, renewable else { return ok(r.url, #"{"ret":0,"data":{"code":401}}"#) }
                validTicket = "TGT-2"; ticketAlive = true
                return ok(r.url, #"{"ret":0,"data":{"code":0,"pword":"PW","tgtinfo":[{"name":"CASTGC","value":"TGT-2","domain":"sso.dlut.edu.cn","expires":"7200"}]}}"#)
            case "getSkeyInfo":
                return ok(r.url, #"{"ret":0,"data":{"skey":"SK2","expires_skey":"8"}}"#)
            case "opening":
                guard r.headers["trideskey"]?.hasPrefix("SK") == true, cookies.contains("whistlekey=SK") else { return ok(r.url, #"{"errcode":10000,"errmsg":"verify no"}"#) }
                let offset = Int(q["offset"]!)!
                let items = (offset..<min(offset + 45, 60)).map { #"{"app_id":"\#($0)","app_name":"服务\#($0)","url":"https://x.dlut.edu.cn/\#($0)","type":"websso","icon":"/i/\#($0).png"}"# }
                return ok(r.url, #"{"errcode":0,"data":{"total":60,"list_data":[\#(items.joined(separator: ","))]}}"#)
            default: return ok(r.url, #"{"errcode":1}"#)
            }
        }
        if r.url.host == "lightapp.m.dlut.edu.cn" {
            return ok(r.url, verifyAlive ? #"{"errcode":0,"data":[{"title":"玉兰卡余额","value":"23.40"}]}"# : #"{"errcode":10001}"#)
        }
        if r.url.host == "sso.dlut.edu.cn" {
            let back = "http://jxgl.dlut.edu.cn/student/ucas-sso/login"
            if cookies.contains("CASTGC=\(validTicket)"), ticketAlive { return redirect(r.url, back + "?ticket=ST-1") }
            return ok(r.url, "<title>统一身份认证</title>")
        }
        let logged = cookies.contains("JSESSIONID=J")
        switch r.url.path {
        case "/student/ucas-sso/login":
            if r.url.query?.contains("ticket=ST-1") == true {
                return redirect(r.url, "/student/for-std/course-table", cookies: [cookie("JSESSIONID", "J", "jxgl.dlut.edu.cn", "/student")])
            }
            return redirect(r.url, "https://sso.dlut.edu.cn/cas/login?service=x")
        case "/student/for-std/course-table":
            guard logged else { return redirect(r.url, "/student/login") }
            return ok(r.url, """
            <select id="allSemesters"><option value="80">2026-2027学年春</option><option value="79" selected="selected">2026-2027学年 秋&nbsp;</option></select>
            <script>data['stdPersonId'] = 9527; var bizTypeId = 2;</script>
            """)
        case "/student/login": return ok(r.url, "<title>登入页面</title>")
        case "/student/for-std/course-table/get-data":
            XCTAssertTrue(text.contains("semesterId=79"))
            return ok(r.url, #"{"lessonIds":[1,2],"timeTableLayoutId":3,"currentWeek":17,"lessonId2Flag":{"1":"publish","2":"draft"}}"#)
        case "/student/ws/schedule-table/timetable-layout":
            return ok(r.url, #"{"result":{"courseUnitList":[{"indexNo":1,"startTime":800,"endTime":845},{"indexNo":2,"startTime":850,"endTime":935},{"indexNo":3,"startTime":"10:05","endTime":"10:50"}]}}"#)
        case "/student/ws/schedule-table/datum":
            let body = JSON(text: r.body ?? "")
            XCTAssertEqual(body?["stdPersonId"].int, 9527)
            XCTAssertTrue(body?.has("weekIndex") ?? false)
            return ok(r.url, """
            {"result":{"lessonList":[{"id":1,"courseName":"高等数学"},{"id":2,"courseName":"未公布的课"}],"scheduleList":[
              {"lessonId":1,"weekday":1,"startTime":800,"endTime":935,"room":{"nameZh":"综一101"},"weekIndex":1,"personName":"张三(1001)"},
              {"lessonId":1,"weekday":1,"startTime":800,"endTime":935,"room":{"nameZh":"综一101"},"weekIndex":2,"personName":"张三(1001)"},
              {"lessonId":1,"weekday":1,"startTime":800,"endTime":935,"room":{"nameZh":"综一101"},"weekIndex":2,"personName":"李四(1002)"},
              {"lessonId":1,"weekday":3,"startTime":1005,"endTime":1050,"room":null,"customPlace":"线上","weekIndex":3,"personName":"张三(1001)"},
              {"lessonId":2,"weekday":5,"startTime":800,"endTime":935,"weekIndex":1,"personName":""}]}}
            """)
        default: return HTTPResponse(status: 404, body: "", url: r.url, location: nil)
        }
    }
    var renewable = true
}

final class MemoryStore: CredentialStore, @unchecked Sendable {
    var session: SchoolSession?; var credentials: Credentials?
    func loadSession() -> SchoolSession? { session }
    func saveSession(_ s: SchoolSession?) { session = s }
    func loadCredentials() -> Credentials? { credentials }
    func saveCredentials(_ c: Credentials?) { credentials = c }
}
struct FakeEncryptor: PasswordEncryptor { func encrypt(_ p: String) throws -> String { "enc(\(p))" } }
final class Clock: @unchecked Sendable { var now = Date() }

final class ClientTests: XCTestCase {
    let school = FakeSchool(), store = MemoryStore(), clock = Clock()
    func make() -> SchoolClient {
        let clock = self.clock
        return SchoolClient(transport: school, store: store, encryptor: FakeEncryptor(),
                            device: DeviceProfile(clientID: "C", systemVersion: "26.2", model: "iPhone"),
                            cardCipher: ReversingCipher(), now: { clock.now })
    }

    func testLoginAndTimetable() async throws {
        let client = make()
        let session = try await client.login(studentNumber: "S001", password: "pw", remember: false)
        XCTAssertEqual(session.name, "测试"); XCTAssertEqual(session.userID, "42"); XCTAssertEqual(session.skeyHours, 8)
        XCTAssertNil(store.credentials)
        let table = try await client.timetable()
        XCTAssertEqual(table.semesterName, "2026-2027学年 秋")
        XCTAssertEqual(table.meetings.count, 3)
        let merged = table.meetings.first { $0.weeks == [2] }
        XCTAssertEqual(merged?.teachers, "张三，李四")
        XCTAssertEqual(merged?.startUnit, 1); XCTAssertEqual(merged?.endUnit, 2)
        XCTAssertEqual(table.meetings.last?.room, "线上"); XCTAssertEqual(table.meetings.last?.startUnit, 3)
        XCTAssertFalse(table.meetings.contains { $0.name == "未公布的课" })
        XCTAssertEqual(table.week(on: clock.now), 17)
        XCTAssertEqual(table.slots.count, 3)
    }

    func testWrongPasswordIsNotCaptcha() async {
        do { _ = try await make().login(studentNumber: "S", password: "bad", remember: true); XCTFail() }
        catch { XCTAssertEqual(error as? SchoolError, .rejected("学号或密码不对，请重新输入")) }
        XCTAssertNil(store.credentials); XCTAssertNil(store.session)
    }

    func testCaptchaKeepsServerSession() async throws {
        school.captchaNeeded = true
        let client = make()
        do { _ = try await client.login(studentNumber: "S", password: "pw", remember: true); XCTFail() }
        catch { XCTAssertEqual(error as? SchoolError, .captchaRequired("aW1n")) }
        _ = try await client.login(studentNumber: "S", password: "pw", captcha: "ab12", remember: true)
        XCTAssertEqual(store.credentials?.password, "pw")
    }

    func testTicketRenewalWithoutPassword() async throws {
        let client = make()
        _ = try await client.login(studentNumber: "S", password: "pw", remember: false)
        clock.now += 2 * 3600; school.ticketAlive = false
        let table = try await client.timetable()
        XCTAssertEqual(table.meetings.count, 3)
        XCTAssertTrue(store.session?.tickets?.contains("TGT-2") ?? false)
        XCTAssertFalse(school.log.filter { $0.contains("whistlenew") }.isEmpty)
    }

    func testSilentSignInWhenRenewalFails() async throws {
        let client = make()
        _ = try await client.login(studentNumber: "S", password: "pw", remember: true)
        school.renewable = false; school.ticketAlive = false; clock.now += 2 * 3600
        let table = try await client.timetable()
        XCTAssertEqual(table.meetings.count, 3)
    }

    func testAsksForLoginWhenNothingWorks() async throws {
        let client = make()
        _ = try await client.login(studentNumber: "S", password: "pw", remember: false)
        school.renewable = false; school.ticketAlive = false; clock.now += 2 * 3600
        do { _ = try await client.timetable(); XCTFail() }
        catch { guard case .needLogin = error as? SchoolError else { return XCTFail("\(error)") } }
    }

    func testChangedPasswordIsForgottenAfterOneTry() async throws {
        let client = make()
        _ = try await client.login(studentNumber: "S", password: "pw", remember: true)
        school.renewable = false; school.ticketAlive = false; school.password = "enc(new)"; clock.now += 2 * 3600
        do { _ = try await client.timetable(); XCTFail() } catch {}
        XCTAssertNil(store.credentials)
        let before = school.log.count
        await client.prepareForWeb()
        // 刚失败过，几分钟内打开网页不再重复续票。
        XCTAssertFalse(school.log.dropFirst(before).contains { $0.contains("whistlenew") && !$0.contains("GET") })
        XCTAssertEqual(school.log.count, before)
    }

    func testKeyRenewalAtHalfLife() async throws {
        let client = make()
        _ = try await client.login(studentNumber: "S", password: "pw", remember: false)
        clock.now += 3 * 3600; await client.renewKeyIfNeeded(); XCTAssertEqual(store.session?.skey, "SK")
        clock.now += 1.1 * 3600; await client.renewKeyIfNeeded(); XCTAssertEqual(store.session?.skey, "SK2")
        let header = await client.webCookies().filter { $0.name == "whistlekey" }.map(\.value)
        XCTAssertEqual(header, ["SK2"])
    }

    func testAppAndWidgetShareRenewedKey() async throws {
        let app = make()
        _ = try await app.login(studentNumber: "S", password: "pw", remember: false)
        clock.now += 4.1 * 3600
        let widget = make()
        _ = await widget.restore()
        async let first: Void = widget.renewKeyIfNeeded()
        async let second: Void = widget.renewKeyIfNeeded()
        _ = await (first, second)
        XCTAssertEqual(store.session?.skey, "SK2")
        let calls = school.log.filter { $0.contains("whistlenew") }.count
        XCTAssertEqual(calls, 2, "登录一次，续期一次")
        // 应用回来时直接用小组件续好的，不再续一遍。
        await app.renewKeyIfNeeded()
        let key = await app.session?.skey
        XCTAssertEqual(key, "SK2")
        XCTAssertEqual(school.log.filter { $0.contains("whistlenew") }.count, calls)
        let header = await app.webCookies().filter { $0.name == "whistlekey" }.map(\.value)
        XCTAssertEqual(header, ["SK2"])
    }

    func testBalanceRetriesAfterTokenExpiry() async throws {
        let client = make()
        _ = try await client.login(studentNumber: "S", password: "pw", remember: true)
        school.verifyAlive = false
        let balance = try await client.cardBalance()
        XCTAssertEqual(balance.amount, "23.40")
    }

    func testServicesPaging() async throws {
        let client = make()
        _ = try await client.login(studentNumber: "S", password: "pw", remember: false)
        let services = try await client.services()
        XCTAssertEqual(services.count, 60)
        XCTAssertEqual(services.first?.iconURL, "https://store.m.dlut.edu.cn/i/0.png")
    }

    func testRestoreAndSignOut() async throws {
        _ = try await make().login(studentNumber: "S", password: "pw", remember: true)
        let again = make()
        let restored = await again.restore()
        XCTAssertEqual(restored?.skey, "SK")
        let names = Set(await again.webCookies().map(\.name))
        XCTAssertEqual(names, ["whistlekey", "CASTGC"])
        await again.signOut()
        XCTAssertNil(store.session); XCTAssertNil(store.credentials)
        let empty = await again.webCookies(); XCTAssertTrue(empty.isEmpty)
    }
}
