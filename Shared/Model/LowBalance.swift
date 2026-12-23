import Foundation

/// 会用完、要去充的三样。
enum Bill: String, CaseIterable, Codable, Sendable { case card, network, electricity }

/// 少到什么程度算不足。
struct LowLimits: Codable, Equatable, Sendable {
    /// 玉兰卡，元。
    var card = 20
    /// 网费按天扣，看还够几天。
    var networkDays = 7
    /// 剩余电量，度。
    var electricity = 10

    static let cardChoices = [10, 20, 30, 50, 100], dayChoices = [3, 5, 7, 10, 14], electricityChoices = [5, 10, 20, 30, 50]
}

extension WidgetSnapshot {
    /// 还没读到时为空，不能当成充足，也不能当成不足。
    func isLow(_ bill: Bill, at now: Date) -> Bool? {
        let limits = limits ?? LowLimits()
        switch bill {
        case .card: return balance.flatMap { Double($0.amount) }.map { $0 < Double(limits.card) }
        case .network: return networkBalance.map { NetworkUsage.isLow($0, at: now, within: limits.networkDays) }
        case .electricity: return electricity.map { $0.degrees < Double(limits.electricity) }
        }
    }
}

/// 余额不足时发的通知。同一次不足只发一条，充上以后重新算。
struct LowNotice: Equatable, Sendable {
    var bill: Bill
    var title: String
    var body: String

    /// 该发哪几条，哪些已经不缺了。没读到的保持原样。
    static func review(_ snapshot: WidgetSnapshot, told: Set<Bill>, use: PowerUse, now: Date) -> (send: [LowNotice], recovered: Set<Bill>) {
        var send: [LowNotice] = [], recovered: Set<Bill> = []
        for bill in Bill.allCases {
            guard let isLow = snapshot.isLow(bill, at: now) else { continue }
            if !isLow { recovered.insert(bill) } else if !told.contains(bill) { send.append(LowNotice(bill, snapshot, use, now)) }
        }
        return (send, recovered)
    }

    private init(_ bill: Bill, _ snapshot: WidgetSnapshot, _ use: PowerUse, _ now: Date) {
        self.bill = bill
        switch bill {
        case .card:
            (title, body) = ("玉兰卡余额不多了", "还有 ¥\(snapshot.balance?.amount ?? "0")，点开就能充")
        case .network:
            let fee = snapshot.networkBalance ?? "0"
            (title, body) = ("网费快用完了", "还有 ¥\(fee)" + (NetworkUsage.days(for: fee, from: now).map { "，够 \($0) 天" } ?? "") + "，点开就能充")
        case .electricity:
            let left = snapshot.electricity?.degrees ?? 0
            (title, body) = ("宿舍电快用完了", "还有 \(Electricity.text(left)) 度" + (use.daysLeft(left).map { "，约够 \($0) 天" } ?? "") + "，点开就能充")
        }
    }

    /// 夜里不吵人，推到早上八点。为空就是现在发。
    static func postpones(at now: Date) -> Date? {
        let calendar = SchoolCalendar.calendar, hour = calendar.component(.hour, from: now)
        guard hour >= 23 || hour < 8, let day = hour < 8 ? now : calendar.date(byAdding: .day, value: 1, to: now) else { return nil }
        return calendar.date(bySettingHour: 8, minute: 0, second: 0, of: day)
    }
}
