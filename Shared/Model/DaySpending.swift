import Foundation

enum Money {
    /// 分换成元，不带正负号，例如 12.50。
    static func yuan(_ cents: Int) -> String {
        let value = abs(cents)
        return "\(value / 100)." + String(format: "%02d", value % 100)
    }
}

/// 某一天到读取那一刻为止花了多少。
struct DaySpending: Codable, Equatable, Sendable {
    var cents: Int
    var readAt: Date

    /// 过了零点，昨天读到的数就不能再当成今天的。
    func amount(on now: Date) -> String? {
        SchoolCalendar.days(from: readAt, to: now) == 0 ? "¥" + Money.yuan(cents) : nil
    }
}
