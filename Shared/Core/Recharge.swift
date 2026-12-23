import Foundation

/// 给玉兰卡充值的付款方式，编号是学校定的。
enum PayWay: String, CaseIterable, Codable, Identifiable, Sendable {
    case wechat = "1", alipay = "4", unionPay = "05", ccb = "2"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wechat: "微信支付"
        case .alipay: "支付宝"
        case .unionPay: "云闪付"
        case .ccb: "建行卡"
        }
    }

    /// 微信和支付宝会跳到各自的应用里付款，另外两种在银行的网页里付。
    var paysInApp: Bool { self == .wechat || self == .alipay }

    var closesAt: String { paysInApp ? "23:50" : "22:50" }
    static let opensAt = "01:00"

    /// 学校写明的停用时段，只用来提醒，能不能付由学校的系统决定。
    func closedNotice(at now: Date) -> String? {
        guard let opens = Bathroom.moment(Self.opensAt, on: now), let closes = Bathroom.moment(closesAt, on: now) else { return nil }
        return now >= opens && now <= closes ? nil : "学校写明\(title)的开放时间是 \(Self.opensAt) 到 \(closesAt)，现在可能付不了"
    }
}

/// 充值页面上的内容。
struct RechargeDesk: Equatable, Sendable {
    /// 充到哪张卡，页面里预填好的学工号。
    var holder: String
    var amounts: [Int] = usualAmounts
    var ways: [PayWay] = PayWay.allCases

    static let usualAmounts = [10, 20, 30, 50, 100, 200]
    static let largest: Decimal = 1000

    static func parse(_ page: String) -> RechargeDesk? {
        guard let holder = HTMLInput.value(of: "idserial", in: page), !holder.isEmpty else { return nil }
        var desk = RechargeDesk(holder: holder)
        let amounts = HTMLTag.all("button", in: page).compactMap { $0["value"].flatMap(Int.init) }.filter { $0 > 0 }
        if !amounts.isEmpty { desk.amounts = amounts }
        let offered = Set(HTMLTag.all("input", in: page).filter { $0["name"] == "payWay" }.compactMap { $0["value"] })
        let ways = PayWay.allCases.filter { offered.contains($0.rawValue) }
        if !ways.isEmpty { desk.ways = ways }
        return desk
    }

    /// 用户填的金额换成学校要的写法。规则和学校网页一致：大于 0，最多 1000，最多两位小数。
    static func amount(_ text: String) -> String? {
        let text = text.trimmingCharacters(in: .whitespaces)
        guard text.range(of: #"^(0|[1-9]\d*)(\.\d{1,2})?$"#, options: .regularExpression) != nil,
              let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")), value > 0, value <= largest else { return nil }
        return text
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
        let page = try await cardPage("/cardpay/openCardPayNew", [("displayflag", "1"), ("id", "28")])
        guard let desk = RechargeDesk.parse(page) else { throw SchoolError.unavailable("学校的充值页面变了，暂时读不出来，可以先用网页版") }
        return desk
    }

    func openRecharge(_ amount: String, by way: PayWay, for holder: String) async throws -> RechargeOrder {
        let params = ["txamt": amount, "payWay": way.rawValue, "idserial": holder]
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
            // 建行没有单独的接口，学校网页是直接提交表单，银行的网页随后打开。
            guard let pass = cardPass else { throw SchoolError.needLogin("玉兰卡的登录状态失效了，请重新登录") }
            let fields = params.merging(["openid": pass.openID]) { $1 }.sorted { $0.key < $1.key }
            let inputs = fields.map { "<input type=\"hidden\" name=\"\($0.key)\" value=\"\(Self.escape($0.value))\">" }.joined()
            let page = "<form method=\"post\" action=\"https://card.m.dlut.edu.cn/ccbpay/transferFromCcb2Card\">\(inputs)</form>"
                + "<script>document.forms[0].submit();</script>"
            return RechargeOrder(way: way, amount: amount, door: .page(page))
        }
    }

    private static let noOrder = SchoolError.unavailable("学校没有返回付款地址，请稍后重试，或打开网页版")

    private func order(_ way: PayWay, _ amount: String, _ door: RechargeOrder.Door, _ result: JSON) -> RechargeOrder {
        RechargeOrder(way: way, amount: amount, door: door, serial: result["partnerjourno"].string, returnURL: result["returnurl"].string)
    }

    private static func escape(_ text: String) -> String {
        [("&", "&amp;"), ("\"", "&quot;"), ("<", "&lt;"), (">", "&gt;")].reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    func result(of order: RechargeOrder) async throws -> RechargeResult {
        guard let serial = order.serial, let returnURL = order.returnURL else { return .pending(nil) }
        return RechargeResult.parse(try await cardPage("/wxpay/queryWxWapPayStatus", [("partnerjourno", serial), ("returnurl", returnURL)], carriesPass: false))
    }
}
