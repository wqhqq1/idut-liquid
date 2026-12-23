import Foundation

/// 这个月的校园网流量，和按套餐算出来的几件事。
///
/// 套餐：每月 20 元，按天扣；含 150 GB，超出后每 GB 1 元。
struct NetworkUsage: Codable, Equatable, Sendable {
    /// 单位和学校一样，都是 MB。
    var used: Double
    var quota = usualQuota
    /// 网络自助里写的账户余额，单位是元。
    var balance: String?
    var readAt: Date

    static let usualQuota = 150.0 * 1024
    static let monthlyFee = 20.0
    static let extraFeePerGB = 1.0

    var usedGB: Double { used / 1024 }
    var quotaGB: Double { quota / 1024 }
    var leftGB: Double { max(quota - used, 0) / 1024 }
    var extraGB: Double { max(used - quota, 0) / 1024 }
    var progress: Double { quota > 0 ? min(used / quota, 1) : 0 }
    var isOver: Bool { used > quota }

    /// 学校给了两个“已用”，和“剩余”对得上的那个才是算钱用的。都对不上时取大的，宁可少说剩余。
    static func parse(_ result: JSON, now: Date) -> NetworkUsage? {
        let quota = result["dynamicFreeFlow"].double.flatMap { $0 > 0 ? $0 : nil } ?? usualQuota
        let known = ["usedTraffic", "dynamicUsedFlow"].compactMap { result[$0].double }.filter { $0 >= 0 }
        let left = result["dynamicRemainFlow"].double
        guard let used = known.first(where: { used in left.map { abs(quota - used - $0) < 1 } ?? false }) ?? known.max() else { return nil }
        return NetworkUsage(used: used, quota: quota, balance: result["fee"].string, readAt: now)
    }

    func isDue(at now: Date) -> Bool { now.timeIntervalSince(readAt) >= WidgetSnapshot.refreshInterval - 60 || !isCurrent(at: now) }

    /// 流量每月清零，上个月读到的数到这个月就不能用了。
    func isCurrent(at now: Date) -> Bool { SchoolCalendar.calendar.isDate(readAt, equalTo: now, toGranularity: .month) }

    // MARK: 用得快不快

    enum Pace: Equatable { case fine, fast, over }

    /// 照现在的速度，月底一共会用多少 GB。月初头两天还看不出来。
    var projectedGB: Double? {
        guard let month = Self.month(of: readAt), readAt.timeIntervalSince(month.start) >= 2 * 86400 else { return nil }
        return usedGB / Self.share(of: readAt)
    }

    var pace: Pace {
        if isOver { return .over }
        return (projectedGB ?? 0) > quotaGB ? .fast : .fine
    }

    /// 这个月过去了多少，0 到 1。
    static func share(of date: Date) -> Double {
        guard let month = month(of: date) else { return 0 }
        return date.timeIntervalSince(month.start) / month.duration
    }

    /// 剩下的流量平均到今天和这个月余下的每一天。
    func dailyGB(at now: Date) -> Double {
        guard let month = Self.month(of: now) else { return leftGB }
        return leftGB / Double(max(SchoolCalendar.days(from: now, to: month.end), 1))
    }

    // MARK: 网费

    /// 某一天要扣多少。每月的钱数固定，平均到那个月的每一天。
    static func dailyFee(on date: Date) -> Double {
        let days = SchoolCalendar.calendar.range(of: .day, in: .month, for: date)?.count ?? 30
        return monthlyFee / Double(days)
    }

    /// 从明天起一天一天地扣，余额还够几天。不算超出的流量，最多数到两年。
    static func days(for balance: String, from now: Date) -> Int? {
        guard var money = Double(balance) else { return nil }
        var count = 0
        while count < 730, let day = SchoolCalendar.calendar.date(byAdding: .day, value: count + 1, to: now) {
            money -= dailyFee(on: day)
            if money < -0.005 { break }
            count += 1
        }
        return count
    }

    /// 网费够用到哪一天。
    static func lastDay(for balance: String, from now: Date) -> Date? {
        days(for: balance, from: now).flatMap { SchoolCalendar.calendar.date(byAdding: .day, value: $0, to: now) }
    }

    /// 够用的天数太少，要提醒。
    static func isLow(_ balance: String, at now: Date, within limit: Int = LowLimits().networkDays) -> Bool { days(for: balance, from: now).map { $0 < limit } ?? false }

    /// 小组件上要不要放充值按钮：选了总是显示，或者选了快用完时显示而且真的快用完了。
    static func offersRecharge(_ balance: String?, always: Bool, whenLow: Bool, at now: Date, within limit: Int = LowLimits().networkDays) -> Bool {
        always || whenLow && balance.map { isLow($0, at: now, within: limit) } ?? false
    }

    // MARK: 写出来

    /// 100 以上不带小数，免得太长。
    static func text(_ gigabytes: Double) -> String { String(format: gigabytes >= 99.95 ? "%.0f" : "%.1f", gigabytes) }

    var paceText: String {
        switch pace {
        case .over: "已超出，约 ¥\(Self.text(extraGB * Self.extraFeePerGB))"
        case .fast: "照这样约超 \(Self.text((projectedGB ?? 0) - quotaGB)) GB"
        case .fine: projectedGB == nil ? "新的一月" : "照这样够用"
        }
    }

    private static func month(of date: Date) -> DateInterval? { SchoolCalendar.calendar.dateInterval(of: .month, for: date) }
}
