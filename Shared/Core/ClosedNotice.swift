import Foundation

/// 学校说现在不办理：为什么，什么时候开放。
struct ClosedNotice: Equatable, Sendable {
    var reason: String
    /// 例如 01:00 至 23:50。学校没写就为空。
    var hours: String?

    init(reason: String, hours: String? = nil) { (self.reason, self.hours) = (reason, hours) }

    /// 从学校的网页或一句说明里认。平常的网页上也会写服务时间，所以只在读不出内容时用它。
    init?(_ page: String) {
        let text = HTMLTag.plainText(page).replacingOccurrences(of: "&nbsp;", with: " ")
        let clock = #"(\d{1,2})[:：](\d{2})(?:[:：]\d{2})?"#
        let hours = Self.groups(#"开放时间\s*[:：]?\s*"# + clock + #"\s*[^\d\s]{1,3}\s*"# + clock, in: text).map { part in
            func moment(_ hour: String, _ minute: String) -> String { (hour.count == 1 ? "0" : "") + "\(hour):\(minute)" }
            return "\(moment(part[0], part[1])) 至 \(moment(part[2], part[3]))"
        }
        // “不在缴费期间，请稍后重试”只留前半句。
        let plain = Self.groups(#"(不在[^\s，。,.；;：:！!]{0,8}(?:期间|时间|时段|范围)内?)"#, in: text)?.first
        let labeled = hours == nil ? nil : Self.groups(#"失败原因\s*[:：]\s*([^\s，。,；;]{2,30})"#, in: text)?.first
        guard let reason = plain ?? labeled else { return nil }
        self.init(reason: reason, hours: hours)
    }

    /// 三种充值平时的开放时间，学校写在充值页面上。这时开放就返回空。
    static func recharge(at now: Date) -> ClosedNotice? {
        let closes = PayWay.allCases.map(\.closesAt).max() ?? "23:50"
        guard let start = Bathroom.moment(PayWay.opensAt, on: now), let end = Bathroom.moment(closes, on: now), now < start || now > end else { return nil }
        return ClosedNotice(reason: "不在缴费期间", hours: "\(PayWay.opensAt) 至 \(closes)")
    }

    /// 学校没写开放时间时，用平时的补上。
    func filled(from usual: ClosedNotice?) -> ClosedNotice { ClosedNotice(reason: reason, hours: hours ?? usual?.hours) }

    var message: String { reason + (hours.map { "，开放时间为 \($0)" } ?? "") }

    private static func groups(_ pattern: String, in text: String) -> [String]? {
        guard let expression = try? NSRegularExpression(pattern: pattern),
              let match = expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
    }
}
