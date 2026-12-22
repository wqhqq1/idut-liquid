import Foundation

/// 学校浴室的编号和开放时间。
struct Bathroom: Codable, Equatable, Sendable {
    /// 还没从学校读到时用的，时间是学校页面上写的。
    static let usual = Bathroom(code: "")

    var code: String
    var opensAt = "00:30"
    var closesAt = "23:50"

    /// 学校只会给一个浴室，网页也只取第一个。
    static func parse(_ result: JSON) -> Bathroom? {
        guard let item = result["data"].array?.first, let code = item["bathroomcode"].string else { return nil }
        return Bathroom(
            code: code, opensAt: item["businessopentime"].string ?? usual.opensAt, closesAt: item["businessclosetime"].string ?? usual.closesAt
        )
    }

    /// 某天的某个钟点，例如 23:50。
    static func moment(_ clock: String, on day: Date) -> Date? {
        let parts = clock.split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2 else { return nil }
        let calendar = SchoolCalendar.calendar
        return calendar.date(byAdding: .minute, value: parts[0] * 60 + parts[1], to: calendar.startOfDay(for: day))
    }

    /// 不能申请的时段里给用户的说明。开放时为空。
    func closedNotice(at now: Date) -> String? {
        guard let opens = Self.moment(opensAt, on: now), let closes = Self.moment(closesAt, on: now) else { return nil }
        if now < opens { return "用水码 \(opensAt) 才开放，到时候再来申请" }
        if now >= closes { return "今天的用水码 \(closesAt) 已停用，明天 \(opensAt) 以后可以申请新的" }
        return nil
    }

    /// 从申请记录里找今天的码。记录里有以前的，所以要核对日期。
    func todaysCode(in orders: JSON, now: Date) -> WaterCode? {
        let today = CardTrade.dayText(now)
        let order = orders["data"].array?.first {
            $0["orderdatetime"].string?.hasPrefix(today) == true && $0["verificationcode"].string != nil
        }
        return order.flatMap { code(from: $0, now: now) }
    }

    func code(from order: JSON, now: Date) -> WaterCode? {
        order["verificationcode"].string.map { WaterCode(digits: $0, issuedAt: now, expiresAt: Self.moment(closesAt, on: now)) }
    }
}

/// 洗浴用水码。请求和学校的“洗浴用水码申请”网页一致，字段名里的拼写也照抄。
extension SchoolClient {
    /// 今天已经申请到的码，没申请过时为空。只读，不会用掉今天的机会。
    func todaysWaterCode() async throws -> WaterCode? {
        // 读不到开放时间也不要紧，按平时的来。
        let bathroom = (try? await readBathroom()) ?? bathroom
        return try await todaysWaterCode(at: bathroom)
    }

    private func todaysWaterCode(at bathroom: Bathroom) async throws -> WaterCode? {
        let orders = try await askCard("/bathroom/getOrderList", ["revokestatus": "1,4", "verificationtype": "1"])
        return bathroom.todaysCode(in: orders, now: now())
    }

    private func readBathroom() async throws -> Bathroom {
        guard let found = Bathroom.parse(try await askCard("/bathroom/queryBoilingBathroom", [:])) else {
            throw SchoolError.unavailable("没读到浴室的开放时间，请稍后重试")
        }
        bathroom = found
        return found
    }

    /// 今天有码就用现成的，没有才申请。学校一天只给一次。停用以后，今天的码也不能再用。
    func waterCode() async throws -> (code: WaterCode, isNew: Bool) {
        let bathroom = try await readBathroom()
        if let notice = bathroom.closedNotice(at: now()) { throw SchoolError.unavailable(notice) }
        if let code = try await todaysWaterCode(at: bathroom) { return (code, false) }
        let reply = try await replyFromCard("/bathroom/orderBathroom", [
            "orderbegintime": bathroom.opensAt, "orderendtime": bathroom.closesAt, "orderdate": CardTrade.dayText(now()),
            "verficationtype": "1", "validtype": "0", "bathroomcode": bathroom.code, "usertype": "1"
        ])
        // 网页是从最外层取的，其他接口都放在 resultData 里，两处都看。
        let order = (reply["data"].array ?? reply["resultData"]["data"].array)?.first
        if let code = order.flatMap({ bathroom.code(from: $0, now: now()) }) { return (code, true) }
        // 回应里没有码时，以申请记录为准，免得明明申请到了却说失败。
        if let code = try? await todaysWaterCode(at: bathroom) { return (code, true) }
        let reason = reply["message"].string ?? reply["resultData"]["message"].string ?? "学校没有说明原因"
        throw SchoolError.unavailable("用水码没申请到：\(reason)")
    }
}
