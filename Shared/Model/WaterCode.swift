import Foundation

/// 洗浴用水码。学校每天只让申请一次。
struct WaterCode: Codable, Hashable, Sendable {
    var digits: String
    var issuedAt: Date
    /// 学校没有给有效期时，按当天有效处理。
    var expiresAt: Date

    init(digits: String, issuedAt: Date, expiresAt: Date? = nil) {
        self.digits = digits
        self.issuedAt = issuedAt
        self.expiresAt = expiresAt ?? Self.endOfDay(issuedAt)
    }

    static func endOfDay(_ date: Date) -> Date {
        let calendar = SchoolCalendar.calendar
        let day = calendar.startOfDay(for: date)
        return calendar.date(byAdding: .day, value: 1, to: day) ?? date.addingTimeInterval(86_400)
    }

    func isValid(at now: Date) -> Bool { now < expiresAt }

    /// 离失效还有几分钟，不足一分钟算一分钟。已经失效时为空。
    func minutesLeft(at now: Date) -> Int? {
        isValid(at: now) ? Int((expiresAt.timeIntervalSince(now) / 60).rounded(.up)) : nil
    }

    /// 按三位或两位分组，对着浴室的机器输入时不容易看错。
    var spaced: String {
        let size = digits.count % 3 == 0 ? 3 : digits.count % 2 == 0 ? 2 : digits.count
        guard digits.count > 4, size > 0 else { return digits }
        return stride(from: 0, to: digits.count, by: size).map { offset in
            String(digits.dropFirst(offset).prefix(size))
        }.joined(separator: " ")
    }

    var validityText: String {
        expiresAt == Self.endOfDay(issuedAt) ? "今天有效" : "\(SchoolCalendar.time(expiresAt)) 前有效"
    }
}
