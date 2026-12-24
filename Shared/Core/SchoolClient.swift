import Foundation

/// 学校接口的统一入口：登录、续期、课表、余额、服务列表。
/// 登录与续期流程移植自 my-dut（GPL-3.0）的 WhistleAuth.kt、SessionRefresher.kt、WhistleHttp.kt。
actor SchoolClient {
    let transport: HTTPTransport
    private let store: CredentialStore
    private let encryptor: PasswordEncryptor
    private let device: DeviceProfile
    let envelope: CardEnvelope
    let now: @Sendable () -> Date

    private var signer = WhistleSigner()
    private(set) var session: SchoolSession?
    private var jar = CookieJar()
    /// 验证码和登录请求要落在同一个服务器会话里。
    private var loginJar = CookieJar()
    private var renewal: Task<Bool, Never>?
    private var keyRenewal: Task<Void, Never>?
    private var silentSignIn: Task<Bool, Never>?
    /// 上一次自动重新登录没成，但和账号密码无关：没有网络，或者学校服务器出错。
    private var signInProblem: SchoolError?
    /// 续票失败后先歇几分钟，免得每打开一个网页都重试一遍。
    private var renewalPausedUntil = Date.distantPast
    /// 重新登录了学校还是不认的，先歇几分钟，免得每个请求都登录一遍。
    private var retryPausedUntil: [SchoolPlace: Date] = [:]
    /// 已经换掉的旧凭据。网页里可能还留着，不能再收回来盖住新的。
    private var retired: Set<String> = []
    /// 卡系统的通行证，只在内存里，过期就重新登录一次。
    var cardPass: CardPass?
    var cardEntry: Task<CardPass, any Error>?
    /// 已经进过网络自助，它的登录状态在 Cookie 里。
    var hasNetworkHelp = false
    /// 最近一次读到的浴室和开放时间。
    var bathroom = Bathroom.usual

    static let desktopAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
        + "(KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36"
    private static let mobileAgent = "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 "
        + "(KHTML, like Gecko) Chrome/122.0.0.0 Mobile Safari/537.36"

    init(
        transport: HTTPTransport, store: CredentialStore, encryptor: PasswordEncryptor,
        device: DeviceProfile, cardCipher: any CardEnvelope.Cipher, now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.transport = transport
        self.store = store
        self.encryptor = encryptor
        self.device = device
        envelope = CardEnvelope(cipher: cardCipher)
        self.now = now
    }

    // MARK: 会话

    /// 启动时从钥匙串恢复。
    func restore() -> SchoolSession? {
        session = store.loadSession()
        rebuildCookies()
        if !device.clientID.isEmpty, var saved = store.loadCredentials(), saved.clientID != device.clientID {
            saved.clientID = device.clientID
            store.saveCredentials(saved)
        }
        return session
    }

    func signOut() {
        session = nil
        forgetVisits()
        retryPausedUntil = [:]
        jar.removeAll()
        loginJar.removeAll()
        retired = []
        store.saveSession(nil)
        store.saveCredentials(nil)
    }

    /// 续期得来的要和存着的那份合起来，重新登录得来的整份换掉。
    private func adopt(_ renewed: SchoolSession, isNew: Bool = false) {
        let session = isNew ? renewed : store.loadSession().map(renewed.merging) ?? renewed
        self.session = session
        if isNew { forgetEverything() }
        renewalPausedUntil = .distantPast
        store.saveSession(session)
        rebuildCookies()
    }

    private func rebuildCookies() {
        guard let session else { return }
        let fresh = session.cookies(now: now())
        let names = Set(fresh.map(\.name)), values = Set(fresh.map(\.value))
        retired.formUnion(jar.cookies.filter { names.contains($0.name) && !values.contains($0.value) }.map(\.value))
        for name in names { jar.removeAll(named: name) }
        for cookie in fresh { jar.store(cookie, now: now()) }
    }

    func webCookies() -> [StoredCookie] { jar.cookies }

    func cookieHeader(for address: String) -> String { URL(string: address).flatMap { jar.header(for: $0, now: now()) } ?? "" }

    /// 某个网站要重新登录时，把它的旧登录状态丢掉，也不再从网页里收回来。
    func dropCookies(of host: String) {
        retired.formUnion(jar.cookies.filter { $0.domain == host }.map(\.value))
        jar.keep { $0.domain != host }
    }

    /// 忘掉已经进过的卡系统和网络自助，下次重新进。和把应用划掉重开一样。
    func forgetVisits() {
        cardPass = nil
        hasNetworkHelp = false
        for host in ["api.m.dlut.edu.cn", "card.m.dlut.edu.cn", "lightapp.m.dlut.edu.cn"] { dropCookies(of: host) }
    }

    /// 换了一次登录，以前的 Cookie 一个都不留，混着用学校会一直说登录过期。
    private func forgetEverything() {
        forgetVisits()
        retired.formUnion(jar.cookies.map(\.value))
        jar.removeAll()
    }

    /// 网页里新产生的登录状态同步回来，原生请求就能接着用。
    func absorb(_ cookies: [StoredCookie]) {
        for cookie in cookies where cookie.domain == "dlut.edu.cn" || cookie.domain.hasSuffix(".dlut.edu.cn") {
            if !retired.contains(cookie.value) { jar.store(cookie, now: now()) }
        }
    }

    /// 网页要从头登录时调用。以前从网页收来的登录状态可能已经过期，都不要了，只留原生页面还在用的那两个系统。
    func dropWebLeftovers() {
        let inUse: Set<String> = ["card.m.dlut.edu.cn", "lightapp.m.dlut.edu.cn"]
        jar.keep { inUse.contains($0.domain) }
        rebuildCookies()
    }

    // MARK: 登录

    func login(studentNumber: String, password: String, captcha: String = "", remember: Bool) async throws -> SchoolSession {
        let session = try await requestLogin(studentNumber: studentNumber, password: password, captcha: captcha)
        adopt(session, isNew: true)
        store.saveCredentials(remember ? Credentials(studentNumber: studentNumber, password: password, clientID: device.clientID) : nil)
        return session
    }

    private func requestLogin(studentNumber: String, password: String, captcha: String, clientID: String? = nil) async throws -> SchoolSession {
        guard let encrypted = try? encryptor.encrypt(password) else {
            throw SchoolError.unavailable("密码加密失败，请重启应用后重试")
        }
        let query = FormEncoding.query([
            ("m", "user"), ("a", "userLoginCas"), ("school", "dlut"),
            ("student_number", studentNumber), ("password", encrypted),
            ("client_id", clientID ?? device.clientID), ("device_type", "android"), ("app_version", "3.3.12"),
            ("uid", "0"), ("platform", "android"), ("city_id", "10"), ("equipment_type", "phone"),
            ("os_version", device.systemVersion), ("phone_type", device.model), ("stu_identity", ""),
            ("verfiy_image_code", captcha), ("identity", "")
        ])
        guard let url = URL(string: SchoolLinks.api + "?" + query) else {
            throw SchoolError.unavailable("登录请求生成失败，请检查学号")
        }
        var headers = ["User-Agent": "Android/\(device.systemVersion)", "Accept": "application/json"]
        headers["Cookie"] = loginJar.header(for: url, now: now())
        headers.merge(signer.headers(for: query, now: now())) { $1 }

        let response = try await transport.send(HTTPRequest(url: url, headers: headers))
        for cookie in response.setCookies { loginJar.store(cookie, now: now()) }
        guard let root = JSON(text: response.body), root.object != nil else {
            throw SchoolError.unavailable("学校服务器返回异常（\(response.status)），请稍后重试")
        }
        signer.calibrate(with: root)

        let code = root["errcode"].int ?? root["status"].int ?? -1
        guard code == 0 else { throw loginError(code, root) }

        let data = root["data"]
        let info = data["my_info"].object != nil ? data["my_info"] : data
        guard let skey = info["skey"].string else {
            throw SchoolError.unavailable("未获取到登录凭据，请稍后重试")
        }
        loginJar.removeAll()
        let current = now()
        let tickets = data["tgtinfo"].array.flatMap { $0.isEmpty ? nil : data["tgtinfo"].raw }.flatMap(JSON.encode)
        return SchoolSession(
            skey: skey,
            skeySavedAt: current,
            skeyHours: data["expires_skey"].int ?? info["expires_skey"].int ?? 7,
            verify: data["verify"].string ?? info["verify"].string,
            tickets: tickets,
            ticketsSavedAt: tickets == nil ? nil : current,
            renewToken: data["pword"].string ?? info["pword"].string,
            name: info["name"].string,
            studentNumber: info["student_number"].string ?? studentNumber,
            identity: info["identity"].string,
            userID: info["user_id"].string,
            signedInAt: current
        )
    }

    private func loginError(_ code: Int, _ root: JSON) -> SchoolError {
        // 只有 60061 才是要验证码；密码错误时服务器也会顺手带一张图。
        if code == 60061 { return .captchaRequired(root["data"]["image"].string ?? "") }
        let wrongPassword = SchoolError.rejected("学号或密码错误，请重新输入")
        if let message = root["errmsg"].string { return code == 94003 && !message.contains("密码") ? wrongPassword : .rejected(message) }
        switch code {
        case 94003, 401: return wrongPassword
        case 404: return .unavailable("学校服务器暂时不可用，请稍后重试")
        default: return .rejected("登录失败（错误码 \(code)）")
        }
    }

    /// 换一张验证码，返回 Base64 图片。
    func captchaImage(studentNumber: String) async -> String? {
        let body = FormEncoding.query([
            ("verfiy_image_code", ""), ("type", "1"), ("student_number", studentNumber), ("school", "dlut"),
            ("device_type", "android"), ("platform", "android"), ("uid", "0"), ("city_id", "10")
        ])
        guard let url = URL(string: SchoolLinks.api + "?m=user&a=checkVerifyImageCode") else { return nil }
        var headers = [
            "Content-Type": "application/x-www-form-urlencoded; charset=UTF-8",
            "User-Agent": "okhttp/4.12.0", "Accept": "application/json"
        ]
        headers["Cookie"] = loginJar.header(for: url, now: now())
        headers.merge(signer.headers(for: body, now: now())) { $1 }
        guard let response = try? await transport.send(HTTPRequest(url: url, method: "POST", headers: headers, body: body))
        else { return nil }
        for cookie in response.setCookies { loginJar.store(cookie, now: now()) }
        return JSON(text: response.body)?["data"]["image"].string
    }

    // MARK: 续期

    private func commonParams(_ session: SchoolSession) -> [(String, String)] {
        var params = [
            ("school", "dlut"), ("device_type", "android"), ("platform", "android"), ("uid", session.userID ?? "0"),
            ("city_id", "10"), ("app_version", "3.3.12"), ("equipment_type", "phone"),
            ("os_version", device.systemVersion), ("phone_type", device.model), ("stu_identity", "")
        ]
        params.append(("student_number", session.studentNumber))
        if let identity = session.identity { params.append(("identity", identity)) }
        if let verify = session.verify { params.append(("verify", verify)) }
        return params
    }

    private func signedCall(_ params: [(String, String)]) async throws -> JSON? {
        guard let session else { throw SchoolError.needLogin("请先登录") }
        let taken = Set(params.map(\.0))
        let query = FormEncoding.query(params + commonParams(session).filter { !taken.contains($0.0) })
        guard let url = URL(string: SchoolLinks.api + "?" + query) else { return nil }
        var headers = ["User-Agent": "Android/\(device.systemVersion)", "Accept": "application/json, text/plain, */*"]
        headers["Cookie"] = jar.header(for: url, now: now())
        headers.merge(signer.headers(for: query, now: now())) { $1 }
        let response = try await transport.send(HTTPRequest(url: url, headers: headers))
        let root = JSON(text: response.body)
        signer.calibrate(with: root)
        return response.isSuccess ? root : nil
    }

    /// skey 用到一半就换新的。换不到时继续用旧的，由后面的请求判断是否失效。
    func renewKeyIfNeeded(before next: Date? = nil) async {
        takeNewerSession()
        if let keyRenewal { return await keyRenewal.value }
        guard let session, session.skeyRefreshDue(at: now(), before: next) else { return }
        let task = Task { await renewKey() }
        keyRenewal = task
        await task.value
        keyRenewal = nil
    }

    /// 应用和小组件共用一份会话，对方续过期就用新的。
    private func takeNewerSession() {
        guard let session, let saved = store.loadSession() else { return }
        let merged = session.merging(saved)
        guard merged != session else { return }
        self.session = merged
        if merged.signedInAt != session.signedInAt { forgetEverything() }
        rebuildCookies()
    }

    private func renewKey() async {
        guard let root = try? await signedCall([("m", "statistics"), ("a", "getSkeyInfo")]),
              root["ret"].int == 0, let skey = root["data"]["skey"].string, var updated = self.session
        else { return }
        updated.skey = skey
        updated.skeySavedAt = now()
        if let hours = root["data"]["expires_skey"].int, hours > 0 { updated.skeyHours = hours }
        adopt(updated)
    }

    /// 保证统一认证票据可用。返回 false 表示只能重新登录。
    private func renewTickets(force: Bool, before next: Date? = nil) async -> Bool {
        guard let session else { return false }
        if !force {
            if !session.ticketRefreshDue(at: now(), before: next) { return true }
            if now() < renewalPausedUntil { return false }
        }
        if let renewal { return await renewal.value }
        let task = Task { await performRenewal() }
        renewal = task
        let result = await task.value
        renewal = nil
        // 只是没有网络的话不用歇，有网了马上就能续。
        var isOffline = false
        if case .network = signInProblem { isOffline = true }
        renewalPausedUntil = result || isOffline ? .distantPast : now().addingTimeInterval(300)
        return result
    }

    private func performRenewal() async -> Bool {
        if takeNewerTickets() { return true }
        if let session, let tickets = session.tickets, let token = session.renewToken,
           let root = try? await signedCall([
               ("m", "user"), ("a", "checkCasService"), ("tgtinfo", tickets), ("pword", token),
               ("student_number", session.studentNumber)
           ]),
           root["ret"].int == 0, root["data"]["code"].int != 401,
           let list = root["data"]["tgtinfo"].array, !list.isEmpty,
           let raw = root["data"]["tgtinfo"].raw, let encoded = JSON.encode(raw), var updated = self.session {
            updated.tickets = encoded
            updated.ticketsSavedAt = now()
            if let token = root["data"]["pword"].string { updated.renewToken = token }
            adopt(updated)
            return true
        }
        // 续票令牌可能刚被另一边用掉了，那就有现成的新票。
        if takeNewerTickets() { return true }
        return await signInAgain()
    }

    private func takeNewerTickets() -> Bool {
        let before = session?.ticketsSavedAt
        takeNewerSession()
        return session?.ticketsSavedAt != before
    }

    /// 用户允许保存密码时，凭据失效后静默重登一次。
    func signInAgain() async -> Bool {
        if let silentSignIn { return await silentSignIn.value }
        let task = Task { await performSilentSignIn() }
        silentSignIn = task
        defer { silentSignIn = nil }
        return await task.value
    }

    private func performSilentSignIn() async -> Bool {
        // 应用或另一个小组件刚登录过，直接用它的。
        let before = session?.signedInAt
        signInProblem = nil
        takeNewerSession()
        if session?.signedInAt != before { return true }
        guard var saved = store.loadCredentials(), saved.canTry(at: now()) else { return false }
        do {
            let fresh = try await requestLogin(studentNumber: saved.studentNumber, password: saved.password, captcha: "", clientID: saved.clientID)
            // 等回应的时候用户可能退出了登录。
            guard session != nil else { return false }
            adopt(fresh, isNew: true)
            guard saved.refusals != nil else { return true }
            saved.resume()
            store.saveCredentials(saved)
            return true
        } catch SchoolError.rejected(let message) where message.contains("密码") {
            // 密码已经不对了（比如改过密码），删掉它，避免反复试错把账号锁住。
            store.saveCredentials(nil)
        } catch SchoolError.rejected, SchoolError.captchaRequired {
            guard session != nil else { return false }
            saved.pause(at: now())
            store.saveCredentials(saved)
        } catch {
            // 没网或学校服务器出错，和密码无关，下次再试。
            signInProblem = error as? SchoolError ?? .unavailable(SchoolError.describe(error))
        }
        return false
    }

    /// 学校的请求出错时，先续上登录再试一次，还不行才把错误抛出去。没有网络和登录本身出的错不管，重来也没用。
    ///
    /// `refresh` 是比重新登录省事的办法，做了就返回 true。它不管用时再用保存的密码重新登录。
    func retrying<Value>(
        _ place: SchoolPlace, refresh: (SchoolError) async -> Bool = { _ in false }, _ work: () async throws -> Value
    ) async throws -> Value {
        guard session != nil else { throw SchoolError.needLogin("请先登录") }
        let before = session?.signedInAt
        var problem: SchoolError
        do { return try await work() } catch let error as SchoolError { problem = error }
        switch problem {
        case .needLogin, .unavailable, .refused: break
        case .network, .rejected, .captchaRequired, .closed: throw problem
        }
        guard now() >= retryPausedUntil[place] ?? .distantPast else { throw problem }

        if await refresh(problem) {
            do { return try await work() } catch let error as SchoolError { problem = error }
        }
        if await signInAgain(after: problem, since: before) {
            do { return try await work() } catch let error as SchoolError { problem = error }
        } else if case .needLogin = problem, let signInProblem {
            // 密码没有问题，只是这会儿登不上，照实说，不说登录过期。
            throw signInProblem
        }
        if case .needLogin = problem { retryPausedUntil[place] = now() + 180 }
        throw problem
    }

    private func signInAgain(after problem: SchoolError, since before: Date?) async -> Bool {
        // 从出错到现在，别处已经重新登录过了。
        let isFresh = session?.signedInAt != before
        switch problem {
        case .needLogin: return isFresh ? true : await signInAgain()
        // 没说是登录的问题。半小时内登录过就不再登，免得学校维护时反复登录。
        case .unavailable: return isFresh || now().timeIntervalSince(before ?? .distantPast) < 1800 ? false : await signInAgain()
        default: return false
        }
    }

    /// 读内容时说登录过期，就像把应用划掉重开那样，用保存的密码从头登录一次。
    ///
    /// `before` 是开始读时用的那次登录的时间。返回 true 表示已经换过登录，值得再读一遍；
    /// 没有网络或学校服务器出错时抛出这个原因，那不是登录过期。
    func startOver(since before: Date?) async throws -> Bool {
        guard session != nil else { return false }
        if session?.signedInAt != before { return true }
        // 刚登录过还是不认，再登一次也没用。
        guard now().timeIntervalSince(before ?? .distantPast) > 60 else { return false }
        if await signInAgain() { return true }
        if let signInProblem { throw signInProblem }
        return false
    }

    /// 打开学校网页或读教务数据前调用。续不上时旧票据可能还有效，所以不报错。
    func prepareForWeb() async {
        await renewKeyIfNeeded()
        _ = await renewTickets(force: false)
    }

    func forceRenewal() async -> Bool { await renewTickets(force: true) }

    /// 小组件每次更新前调用，在后台把登录状态一直续下去。`next` 是下次更新的时间。
    func keepAlive(until next: Date) async {
        await renewKeyIfNeeded(before: next)
        _ = await renewTickets(force: false, before: next)
    }

    /// 能不能在登录过期后自己重新登录。
    nonisolated static func canSignInAgain(_ store: CredentialStore, at now: Date) -> Bool {
        store.loadCredentials()?.canTry(at: now) == true
    }

    // MARK: 课表

    func timetable() async throws -> Timetable {
        guard session != nil else { throw SchoolError.needLogin("请先登录") }
        await prepareForWeb()
        return try await retrying(.timetable) { _ in await renewTickets(force: true) } _: { try await loadTimetable() }
    }

    private func loadTimetable() async throws -> Timetable {
        var page = try await follow(SchoolLinks.courseTable)
        if page.isLoginPage {
            _ = try await follow(SchoolLinks.academicLogin)
            page = try await follow(SchoolLinks.courseTable)
        }
        try page.checkAcademic()
        guard let info = TimetableParser.page(page.body) else {
            throw SchoolError.unavailable("课表页面读取失败，请稍后重试或使用网页版")
        }

        let dataPage = try await follow(
            "\(SchoolLinks.courseTable)/get-data?bizTypeId=\(info.businessType)&semesterId=\(FormEncoding.encode(info.semesterID))"
        )
        try dataPage.checkAcademic()
        guard let data = TimetableParser.courseData(dataPage.body), let lessonIDs = data["lessonIds"].raw as? [Any] else {
            throw SchoolError.unavailable("课表读取失败，请稍后重试")
        }
        let current = now()
        let firstMonday = data["currentWeek"].int.flatMap { week in
            week > 0 ? SchoolCalendar.firstMonday(currentWeek: week, now: current) : nil
        }
        guard !lessonIDs.isEmpty else {
            return Timetable(semesterName: info.semesterName, meetings: [], slots: TimeSlot.standard, firstMonday: firstMonday)
        }

        var slots = TimeSlot.standard
        if let layout = data["timeTableLayoutId"].int ?? data["layoutId"].int,
           let body = JSON.encode(["timeTableLayoutId": layout]),
           let response = try? await follow(SchoolLinks.academicBase + "/ws/schedule-table/timetable-layout", post: .academic(body)),
           response.isSuccess {
            slots = TimetableParser.slots(response.body) ?? slots
        }

        let person: Any = info.studentPersonID.flatMap { Int($0) } ?? NSNull()
        let request: [String: Any] = [
            "lessonIds": lessonIDs, "studentId": NSNull(), "stdPersonId": person, "weekIndex": NSNull()
        ]
        guard let body = JSON.encode(request) else { throw SchoolError.unavailable("课表读取失败，请稍后重试") }
        let datum = try await follow(SchoolLinks.academicBase + "/ws/schedule-table/datum", post: .academic(body))
        try datum.checkAcademic()
        guard let meetings = TimetableParser.meetings(datum.body, courseData: data, slots: slots) else {
            throw SchoolError.unavailable("课表读取失败，请稍后重试")
        }
        return Timetable(semesterName: info.semesterName, meetings: meetings, slots: slots, firstMonday: firstMonday)
    }

    /// 要提交的内容和它需要的请求头。
    struct Post {
        var body: String
        var headers: [String: String]

        static func academic(_ json: String) -> Post {
            Post(body: json, headers: [
                "Content-Type": "application/json;charset=UTF-8", "Origin": "http://jxgl.dlut.edu.cn",
                "Referer": SchoolLinks.courseTable, "X-Requested-With": "XMLHttpRequest"
            ])
        }
    }

    /// 手动跟随跳转，每一跳都收下 Cookie。
    func follow(
        _ address: String, post: Post? = nil, agent: String = desktopAgent, extra: [String: String] = [:]
    ) async throws -> HTTPResponse {
        try await visit(address, post: post, agent: agent, extra: extra).last
    }

    /// 和 `follow` 一样，还给出一路上经过的网址。`fix` 可以把要跳去的地址换掉。
    func visit(
        _ address: String, post: Post? = nil, agent: String, extra: [String: String] = [:], fix: (String) -> String = { $0 }
    ) async throws -> (pages: [URL], last: HTTPResponse) {
        guard var url = URL(string: address) else { throw SchoolError.unavailable("地址无效") }
        var post = post, pages = [url]
        for _ in 0..<10 {
            var headers = ["User-Agent": agent, "Accept": "application/json, text/html, */*", "Accept-Language": "zh-CN,zh;q=0.9"]
            headers.merge(extra) { $1 }
            headers.merge(post?.headers ?? [:]) { $1 }
            headers["Cookie"] = jar.header(for: url, now: now())
            let response = try await transport.send(
                HTTPRequest(url: url, method: post == nil ? "GET" : "POST", headers: headers, body: post?.body)
            )
            for cookie in response.setCookies { jar.store(cookie, now: now()) }
            guard (300..<400).contains(response.status), let location = response.location,
                  let next = URL(string: location, relativeTo: url).flatMap({ URL(string: fix($0.absoluteString)) }) else { return (pages, response) }
            url = next
            pages.append(url)
            post = nil
        }
        throw SchoolError.unavailable("登录跳转次数过多，请稍后重试")
    }

    // MARK: 玉兰卡

    func cardBalance() async throws -> CardBalance {
        guard session != nil else { throw SchoolError.needLogin("请先登录") }
        await renewKeyIfNeeded()
        return try await retrying(.balance) { try await requestBalance() }
    }

    private func requestBalance() async throws -> CardBalance {
        var address = SchoolLinks.cardBalance
        if let verify = session?.verify { address += "?verify=" + FormEncoding.encode(verify) }
        let response = try await follow(address, agent: Self.mobileAgent, extra: ["Referer": "https://card.m.dlut.edu.cn/"])
        if response.isSuccess {
            if let balance = CardBalance.parse(response.body) { return balance }
            // 令牌失效时这个接口也返回 200，只是带一个错误码。
            if let code = JSON(text: response.body)?["errcode"].int, code != 0 {
                throw SchoolError.needLogin("登录已过期，请重新登录")
            }
        }
        if [401, 403].contains(response.status) { throw SchoolError.needLogin("登录已过期，请重新登录") }
        throw SchoolError.unavailable("余额读取失败，请稍后重试或使用网页版")
    }

    // MARK: 服务列表

    func services() async throws -> [SchoolService] {
        guard session != nil else { throw SchoolError.needLogin("请先登录") }
        await renewKeyIfNeeded()
        return try await retrying(.services) { try await loadServices() }
    }

    private static let pageSize = 45

    private func loadServices() async throws -> [SchoolService] {
        // 学校偶尔会改筛选参数，依次尝试几种写法。
        let variants = [
            "list_type=opening&type=popularity&category=all", "list_type=opening&type=time&category=all",
            "list_type=opening", "list_type=all&type=popularity&category=all"
        ]
        for variant in variants {
            var services: [SchoolService] = []
            var offset = 0
            for _ in 0..<10 {
                guard let page = try await servicePage(variant, offset: offset), !page.services.isEmpty else { break }
                let known = Set(services.map(\.id))
                let fresh = page.services.filter { !known.contains($0.id) }
                if fresh.isEmpty { break }
                services += fresh
                offset += Self.pageSize
                if page.services.count < Self.pageSize { break }
                if let total = page.total, total > 0, offset >= total { break }
            }
            if !services.isEmpty { return services }
        }
        throw SchoolError.unavailable("服务列表读取失败，请稍后重试")
    }

    private func servicePage(_ variant: String, offset: Int) async throws -> (services: [SchoolService], total: Int?)? {
        guard let session else { throw SchoolError.needLogin("请先登录") }
        var params: [(String, String)] = []
        if let verify = session.verify { params.append(("verify", verify)) }
        params += [("school", "dlut"), ("device_type", "android"), ("platform", "android"), ("uid", "0"), ("app_version", "3.3.12")]
        if let userID = session.userID { params.append(("aid", userID)) }
        params += [
            ("city_id", "10"), ("identity", session.identity ?? "student"), ("stu_identity", ""),
            ("student_number", session.studentNumber)
        ]
        let query = "m=app&a=opening&offset=\(offset)&limit=\(Self.pageSize)&\(variant)&" + FormEncoding.query(params)
        guard let url = URL(string: SchoolLinks.api + "?" + query) else { return nil }
        var headers = [
            "Accept": "application/json", "User-Agent": "Android/\(device.systemVersion)",
            "Cookie": "whistlekey=\(session.skey)", "trideskey": session.skey
        ]
        headers.merge(signer.headers(for: query, now: now())) { $1 }
        let response = try await transport.send(HTTPRequest(url: url, headers: headers))
        if [401, 403].contains(response.status) { throw SchoolError.needLogin("登录已过期，请重新登录") }
        guard response.isSuccess, let root = JSON(text: response.body) else {
            throw SchoolError.unavailable("服务列表读取失败，请稍后重试")
        }
        signer.calibrate(with: root)
        let code = root["errcode"].int ?? 0
        if code == 10000 || code == 10001 || (root["errmsg"].string ?? "").lowercased().contains("verify") {
            throw SchoolError.needLogin("登录已过期，请重新登录")
        }
        guard code == 0, (root["ret"].int ?? 0) == 0 else { return nil }
        return SchoolService.parsePage(root)
    }
}

/// 学校那边各自管登录的几处。一处总是不认登录时，不影响别处重试。
enum SchoolPlace: Hashable, Sendable { case card, balance, services, timetable, network }

private extension HTTPResponse {
    var isLoginPage: Bool {
        let address = url.absoluteString
        return address.contains("sso.dlut.edu.cn") || address.contains("/student/login")
            || body.contains("<title>统一身份认证") || body.contains("统一身份认证平台") || body.contains("<title>登入页面")
    }

    func checkAcademic() throws {
        if isLoginPage || status == 401 || status == 403 {
            throw SchoolError.needLogin("教务系统登录已过期，请重新登录")
        }
        if status >= 400 { throw SchoolError.unavailable("教务系统暂时不可用（\(status)），请稍后重试") }
    }
}
