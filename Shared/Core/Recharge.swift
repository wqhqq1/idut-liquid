import Foundation

/// 钱充到哪里。三种充值的步骤一样，接口和规则不同。
enum RechargeKind: String, CaseIterable, Codable, Sendable {
    case card, network, electricity

    var title: String {
        switch self {
        case .card: "充值"
        case .network: "网费充值"
        case .electricity: "电费充值"
        }
    }
    /// 一次最多充多少。
    var largest: Int { self == .card ? 1000 : 100 }
    var usualAmounts: [Int] { self == .card ? [10, 20, 30, 50, 100, 200] : [10, 20, 30, 50, 80, 100] }
    var ways: [PayWay] { self == .card ? [.wechat, .alipay, .unionPay, .ccb] : [.campusCard, .wechat, .alipay, .unionPay, .ccb] }
}

/// 付款方式。存下来的是这里的编号，发给学校的用 `code(for:)`，同一种方式在两个页面里编号可能不同。
enum PayWay: String, CaseIterable, Codable, Identifiable, Sendable {
    case wechat = "1", alipay = "4", unionPay = "05", ccb = "2", campusCard = "card"

    var id: String { rawValue }

    /// 学校定的编号。
    func code(for kind: RechargeKind) -> String {
        switch self {
        case .campusCard: "2"
        case .ccb: kind == .card ? "2" : "3"
        default: rawValue
        }
    }

    var title: String {
        switch self {
        case .wechat: "微信支付"
        case .alipay: "支付宝"
        case .unionPay: "云闪付"
        case .ccb: "建行卡"
        case .campusCard: "玉兰卡"
        }
    }

    /// 微信和支付宝会跳到各自的应用里付款，银行的在它们的网页里付，玉兰卡直接扣卡里的钱。
    var paysInApp: Bool { self == .wechat || self == .alipay }
    var paysAtOnce: Bool { self == .campusCard }

    var closesAt: String { self == .unionPay || self == .ccb ? "22:50" : "23:50" }
    static let opensAt = "01:00"

    /// 学校写明的停用时段，各种方式不一样。只用来提醒，能不能付由学校的系统决定。
    func closedNotice(at now: Date) -> String? {
        guard let opens = Bathroom.moment(Self.opensAt, on: now), let closes = Bathroom.moment(closesAt, on: now) else { return nil }
        return now >= opens && now <= closes ? nil : "\(title)不在缴费期间，开放时间为 \(Self.opensAt) 至 \(closesAt)"
    }
}

/// 充值页面上的内容。
struct RechargeDesk: Equatable, Sendable {
    /// 充网费和电费要选校区，三个校区是分开的。
    struct Campus: Equatable, Hashable, Identifiable, Sendable {
        var id: String
        var name: String
    }

    var kind = RechargeKind.card
    /// 充到哪张卡或哪个网费账号，页面里预填好的学工号。
    var holder: String
    var amounts: [Int]
    var ways: [PayWay]
    // 下面几样只有网费和电费用。
    var campuses: [Campus] = []
    var campus: String?
    /// 网费余额，单位是元。充电费时是剩余电量，单位是度。
    var balance: String?
    /// 电表号和是哪间宿舍，只有电费用。
    var meter: String?
    var room: String?
    var building: String?
    /// 上次在学校网页里用的付款方式。
    var lastWay: PayWay?
    /// 学校给每种付款方式配的图。
    var icons: [PayWay: String] = [:]

    init(kind: RechargeKind = .card, holder: String, amounts: [Int]? = nil, ways: [PayWay]? = nil) {
        (self.kind, self.holder, self.amounts, self.ways) = (kind, holder, amounts ?? kind.usualAmounts, ways ?? kind.ways)
    }

    /// 玉兰卡充值的网页。
    static func parse(_ page: String) -> RechargeDesk? {
        guard let holder = HTMLInput.value(of: "idserial", in: page), !holder.isEmpty else { return nil }
        var desk = RechargeDesk(holder: holder)
        let amounts = HTMLTag.all("button", in: page).compactMap { $0["value"].flatMap(Int.init) }.filter { $0 > 0 }
        if !amounts.isEmpty { desk.amounts = amounts }
        let offered = Set(HTMLTag.all("input", in: page).filter { $0["name"] == "payWay" }.compactMap { $0["value"] })
        let ways = desk.kind.ways.filter { offered.contains($0.code(for: .card)) }
        if !ways.isEmpty { desk.ways = ways }
        desk.icons = icons(in: page, choices: "payWay", for: .card)
        return desk
    }

    /// 每种付款方式占一行，行里第一张图就是它的标志，后面跟着选它的圆钮。
    private static func icons(in page: String, choices name: String, for kind: RechargeKind) -> [PayWay: String] {
        guard let expression = try? NSRegularExpression(pattern: #"(?is)<li\b[^>]*>.*?</li>"#) else { return [:] }
        var found: [PayWay: String] = [:]
        for match in expression.matches(in: page, range: NSRange(page.startIndex..., in: page)) {
            guard let range = Range(match.range, in: page) else { continue }
            let row = String(page[range])
            guard let code = HTMLTag.all("input", in: row).first(where: { $0["name"] == name })?["value"],
                  let way = kind.ways.first(where: { $0.code(for: kind) == code }),
                  let source = HTMLTag.all("img", in: row).first?["src"], !source.isEmpty,
                  let url = URL(string: source, relativeTo: URL(string: "https://card.m.dlut.edu.cn/"))?.absoluteURL,
                  url.scheme == "https" else { continue }
            found[way] = url.absoluteString
        }
        return found
    }

    /// 网费充值的网页。校区先按学校记的院系猜，上次选过的由 `choose` 换上。
    static func parseNetwork(_ page: String) -> RechargeDesk? {
        guard var desk = parse(page, as: .network, campusPrefix: "N") else { return nil }
        let department = HTMLInput.value(of: "departnameStr", in: page) ?? ""
        desk.campus = desk.campuses.first { department.contains($0.name) }?.id
        return desk
    }

    /// 电费充值的网页。电量和电表要另外查。
    static func parseElectricity(_ page: String) -> RechargeDesk? { parse(page, as: .electricity, campusPrefix: "E") }

    /// 两个网页的排法一样，校区编号的开头不同。
    private static func parse(_ page: String, as kind: RechargeKind, campusPrefix: String) -> RechargeDesk? {
        guard let holder = HTMLInput.value(of: "idserial", in: page), !holder.isEmpty else { return nil }
        var desk = RechargeDesk(kind: kind, holder: holder)
        let option = #"(?is)<option\b[^>]*\bvalue\s*=\s*["']("# + campusPrefix + #"\w+)["'][^>]*>\s*([^<]+?)\s*</option>"#
        if let expression = try? NSRegularExpression(pattern: option) {
            desk.campuses = expression.matches(in: page, range: NSRange(page.startIndex..., in: page)).compactMap { match in
                guard let id = Range(match.range(at: 1), in: page), let name = Range(match.range(at: 2), in: page) else { return nil }
                return Campus(id: String(page[id]), name: String(page[name]))
            }
        }
        let offered = Set(HTMLTag.all("input", in: page).filter { $0["name"] == "pay" }.compactMap { $0["value"] })
        let ways = desk.kind.ways.filter { offered.contains($0.code(for: kind)) }
        if !ways.isEmpty { desk.ways = ways }
        desk.icons = icons(in: page, choices: "pay", for: kind)
        return desk
    }

    /// 换成学校记着的上次选择。
    mutating func choose(last info: JSON) {
        let names = kind == .electricity ? (campus: "elelastbind", way: "elepayWay") : (campus: "netlastbind", way: "netpayWay")
        if let campus = info[names.campus].string.flatMap({ JSON(text: $0) })?["factorycode"].string, campuses.contains(where: { $0.id == campus }) { self.campus = campus }
        let code = info["paylastbind"].string.flatMap { JSON(text: $0) }?[names.way].string
        lastWay = ways.first { $0.code(for: kind) == code }
    }

    mutating func fill(_ found: ElectricMeter) {
        (balance, meter, room, building) = (found.left, found.number, found.room, found.building)
    }

    /// 用户填的金额换成学校要的写法。规则和学校网页一致：大于 0，不超过上限，最多两位小数。
    static func amount(_ text: String, upTo largest: Int = RechargeKind.card.largest) -> String? {
        let text = text.trimmingCharacters(in: .whitespaces)
        guard text.range(of: #"^(0|[1-9]\d*)(\.\d{1,2})?$"#, options: .regularExpression) != nil,
              let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")), value > 0, value <= Decimal(largest) else { return nil }
        return text
    }

    /// 元换成分，写法和学校网页的 `yuanToFen` 一致：多出来的小数直接去掉。
    static func fen(_ yuan: String) -> String {
        let parts = yuan.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let cents = parts.count > 1 ? String(parts[1].prefix(2)).padding(toLength: 2, withPad: "0", startingAt: 0) : "00"
        let text = String((String(parts.first ?? "") + cents).drop { $0 == "0" })
        return text.isEmpty ? "0" : text
    }
}

/// 网费还剩多少，给小组件显示用。
struct NetworkFee: Codable, Equatable, Sendable {
    var amount: String
    var campus: String
    var readAt: Date

    init(amount: String, campus: String, readAt: Date) { (self.amount, self.campus, self.readAt) = (amount, campus, readAt) }

    init?(_ desk: RechargeDesk, readAt: Date) {
        guard desk.kind == .network, let campus = desk.campus, let amount = desk.balance else { return nil }
        self.init(amount: amount, campus: campus, readAt: readAt)
    }
}

/// 学校开好的一笔充值单。开了单还没有付款，不付就自动作废。
struct RechargeOrder: Equatable, Sendable {
    /// 接下来去哪里付款。
    enum Door: Equatable, Sendable {
        /// 打开这个地址，它会叫起微信。
        case address(URL)
        /// 打开这段网页，它会自己提交。
        case page(String)
        /// 已经从玉兰卡里扣了，不用再去哪里付。
        case paid
        /// 扣款的请求发出去了，但没收到学校的答复，扣没扣要看余额。
        case unknown
    }

    var way: PayWay
    var amount: String
    var door: Door
    /// 查结果用的两个编号。建行的网页不给，只能看余额。
    var serial: String?
    var returnURL: String?
}

enum RechargeResult: Equatable, Sendable {
    case paid
    /// 还没查到，附带学校的说明。
    case pending(String?)

    static func parse(_ page: String) -> RechargeResult {
        let text = HTMLTag.plainText(page)
        // 网页上可能写着“支付成功后请返回”之类的提示，所以同时有失败或查询中的字样时不算。
        let isUndecided = ["失败", "查询中", "处理中", "未支付", "未付款", "等待"].contains(where: text.contains)
        if !isUndecided, ["支付成功", "充值成功", "交易成功"].contains(where: text.contains) { return .paid }
        let reason = text.range(of: "失败原因：").map { text[$0.upperBound...].split(separator: " ").first.map(String.init) } ?? nil
        return .pending(reason)
    }
}

/// 付款要去的应用，和付完以后怎么回来。默认都是回到浏览器里的学校网页，这里换成回到本应用。
enum PaymentApp {
    /// 微信只肯跳回学校在它那里登记过的域名，所以把这个域名本身登记成本应用的网址协议。
    static let schoolScheme = "card.m.dlut.edu.cn"

    /// 给微信的中转网页加上付完要去的地址。签名等其他参数原样保留。
    static func returning(_ url: URL) -> URL {
        let parts = url.absoluteString.split(separator: "?", maxSplits: 1).map(String.init)
        let query = parts.count > 1 ? parts[1].split(separator: "&").filter { !$0.hasPrefix("redirect_url=") }.map(String.init) : []
        return URL(string: parts[0] + "?" + (query + ["redirect_url=\(schoolScheme)%3A%2F%2Fwxpay%2F"]).joined(separator: "&")) ?? url
    }

    /// 支付宝的跳转地址里写着付完回哪个应用（新版写在两个地方），都换成自己。
    static func address(_ url: URL, returningTo scheme: String) -> URL {
        guard url.scheme?.lowercased().hasPrefix("alipay") == true else { return url }
        let text = url.absoluteString.replacingOccurrences(
            of: #"(%22(?:h5)?fromAppUrlScheme%22%3A%22)[A-Za-z0-9.+\-]+(%22)"#, with: "$1\(scheme)$2", options: [.regularExpression, .caseInsensitive]
        )
        return URL(string: text) ?? url
    }

    /// 微信或支付宝付完以后打开本应用用的地址。
    static func isReturn(_ url: URL) -> Bool {
        let scheme = url.scheme?.lowercased()
        return scheme == schoolScheme || scheme == AppLink.scheme && AppLink(url) == nil
    }
}

/// 充值。请求和学校的“玉兰卡充值”网页一致，这里只开单，付款都在微信、支付宝或银行那边由用户自己完成。
extension SchoolClient {
    static let rechargePage = "https://card.m.dlut.edu.cn/cardpay/openCardPayNew"

    func rechargeDesk() async throws -> RechargeDesk {
        try await cardPage(
            "/cardpay/openCardPayNew", [("displayflag", "1"), ("id", "28")], missing: "充值页面读取失败，请稍后重试或使用网页版", RechargeDesk.parse
        )
    }

    /// 打开一种充值的页面。没到开放时间时说明原因，不说读取失败。
    func desk(_ kind: RechargeKind) async throws -> RechargeDesk {
        do {
            return switch kind {
            case .card: try await rechargeDesk()
            case .network: try await networkDesk()
            case .electricity: try await electricityDesk()
            }
        } catch let error as SchoolError {
            switch error {
            case .refused(let text): if let notice = ClosedNotice(text) { throw SchoolError.closed(notice.filled(from: .recharge(at: now()))) }
            case .closed(let notice): throw SchoolError.closed(notice.filled(from: .recharge(at: now())))
            case .unavailable, .needLogin: break
            default: throw error
            }
            // 学校的说明没认出来，就按平时的开放时间判断。
            throw ClosedNotice.recharge(at: now()).map(SchoolError.closed) ?? error
        }
    }

    /// 网费充值的页面、上次选的校区和付款方式，还有那个校区的网费余额。
    func networkDesk() async throws -> RechargeDesk {
        var desk = try await cardPage(
            "/netpay/openNetPay", [("displayflag", "1"), ("id", "29")], missing: "网费页面读取失败，请稍后重试或使用网页版", RechargeDesk.parseNetwork
        )
        // 上次的选择读不到也不要紧，还能自己选。
        if let last = try? await askCard("/myaccount/querywechatUserLastInfo", ["idserial": desk.holder]) { desk.choose(last: last) }
        if let campus = desk.campus { desk.balance = try await networkBalance(of: desk.holder, in: campus) }
        return desk
    }

    /// 只要网费余额。校区还不知道时，先看学校记着上次选的是哪个。
    func networkFee(in campus: String?, now: Date) async throws -> NetworkFee {
        if let campus, let holder = session?.studentNumber, let amount = try? await networkBalance(of: holder, in: campus) {
            return NetworkFee(amount: amount, campus: campus, readAt: now)
        }
        guard let fee = NetworkFee(try await networkDesk(), readAt: now) else { throw SchoolError.unavailable("请先在网费充值中选择校区") }
        return fee
    }

    func networkBalance(of holder: String, in campus: String) async throws -> String {
        try await askCard(
            "/channel/queryNetAccBalance", ["netaccno": holder, "factorycode": campus], missing: "网费余额读取失败，请稍后重试"
        ) { $0["netaccbal"].string }
    }

    /// 充网费。除了玉兰卡，都只是开单。用玉兰卡会立刻扣卡里的钱，要用户确认过再调用。
    func openNetworkRecharge(_ amount: String, by way: PayWay, at desk: RechargeDesk) async throws -> RechargeOrder {
        guard let campus = desk.campus, let balance = desk.balance else { throw SchoolError.unavailable("请先选择校区") }
        let params = [
            "txamt": amount, "payWay": way.code(for: .network), "idserial": desk.holder, "factorycode": campus,
            "payorderno": "", "netbalance": RechargeDesk.fen(balance)
        ]
        switch way {
        case .wechat:
            let result = try await askCard("/wxpay/consumeFromWxToNet", params.merging(["tradetype": "WAP"]) { $1 }, numbers: ["type": 0])
            guard let address = result["mweb_url"].string.flatMap(URL.init(string:)), address.scheme == "https" else { throw Self.noOrder }
            return order(way, amount, .address(address), result)
        case .alipay, .unionPay:
            let result = try await askCard(way == .alipay ? "/netpay/transferFromAlipay2Net" : "/netpay/transferFromUnionPayNet", params)
            guard let page = result["htmlpost"].string else { throw Self.noOrder }
            return order(way, amount, .page(page), result)
        case .ccb:
            return RechargeOrder(way: way, amount: amount, door: .page(try await form("/netpay/transferFromCcb2Net", params)))
        case .campusCard:
            let reply = try await askCardOnce("/netpay/consumeFromYktToNet", params.merging(["paytxamt": amount, "partnerjourno": "", "txdate": ""]) { $1 })
            return RechargeOrder(way: way, amount: amount, door: reply == nil ? .unknown : .paid)
        }
    }

    func openRecharge(_ amount: String, by way: PayWay, for holder: String) async throws -> RechargeOrder {
        let params = ["txamt": amount, "payWay": way.code(for: .card), "idserial": holder]
        switch way {
        case .wechat:
            let result = try await askCard("/wxpay/transferFromWx2Card", params.merging(["tradetype": "WAP"]) { $1 }, numbers: ["type": 0])
            guard let address = result["mweb_url"].string.flatMap(URL.init(string:)), address.scheme == "https" else { throw Self.noOrder }
            return order(way, amount, .address(address), result)
        case .alipay, .unionPay:
            let path = way == .alipay ? "/alipay/transferFromAlipay2Card" : "/alipay/transferFromUnionPayCard"
            let result = try await askCard(path, params)
            guard let page = result["htmlpost"].string else { throw Self.noOrder }
            return order(way, amount, .page(page), result)
        case .ccb:
            return RechargeOrder(way: way, amount: amount, door: .page(try await form("/ccbpay/transferFromCcb2Card", params)))
        case .campusCard:
            throw SchoolError.unavailable("不支持用玉兰卡为自身充值")
        }
    }

    /// 建行没有单独的接口，学校网页是直接提交表单，银行的网页随后打开。
    func form(_ path: String, _ params: [String: String]) async throws -> String {
        let pass = try await enterCard()
        let fields = params.merging(["openid": pass.openID]) { $1 }.sorted { $0.key < $1.key }
        let inputs = fields.map { "<input type=\"hidden\" name=\"\($0.key)\" value=\"\(Self.escape($0.value))\">" }.joined()
        return "<form method=\"post\" action=\"https://card.m.dlut.edu.cn\(path)\">\(inputs)</form><script>document.forms[0].submit();</script>"
    }

    static let noOrder = SchoolError.unavailable("下单失败，请稍后重试或使用网页版")

    func order(_ way: PayWay, _ amount: String, _ door: RechargeOrder.Door, _ result: JSON) -> RechargeOrder {
        RechargeOrder(way: way, amount: amount, door: door, serial: result["partnerjourno"].string, returnURL: result["returnurl"].string)
    }

    private static func escape(_ text: String) -> String {
        [("&", "&amp;"), ("\"", "&quot;"), ("<", "&lt;"), (">", "&gt;")].reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    func result(of order: RechargeOrder) async throws -> RechargeResult {
        guard let serial = order.serial, let returnURL = order.returnURL else { return .pending(nil) }
        return try await cardPage(
            "/wxpay/queryWxWapPayStatus", [("partnerjourno", serial), ("returnurl", returnURL)], carriesPass: false, missing: "", RechargeResult.parse
        )
    }
}
