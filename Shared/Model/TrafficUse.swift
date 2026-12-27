import Foundation

/// 只存本月累计用量和套餐上限（GB），不存余额。
struct TrafficReading: Codable, Equatable, Sendable {
    var at: Date
    var used: Double
    var quota: Double
}

struct TrafficLog: Sendable {
    private let file: ReadingFile<TrafficReading>

    init(folder: URL? = ReadingFile<TrafficReading>.folder) {
        file = ReadingFile(file: folder?.appendingPathComponent("local.idut.traffic.json"))
    }

    func load() -> [TrafficReading] { file.load() }
    func clear() { file.clear() }

    func add(_ usage: NetworkUsage) {
        let old = load()
        guard usage.readAt > (old.last?.at ?? .distantPast) else { return }
        var readings = old.filter { usage.readAt.timeIntervalSince($0.at) <= 15 * 86400 }
        readings.append(TrafficReading(at: usage.readAt, used: usage.usedGB, quota: usage.quotaGB))
        file.save(readings)
    }
}

struct TrafficUse {
    var days: [DailyUse.Day]
    var fees: [DailyUse.Day]
    var perDay: Double?

    init(_ readings: [TrafficReading], now: Date, count: Int = 14) {
        var traffic = DailyUse(now: now, count: count), extra = traffic
        let calendar = SchoolCalendar.calendar
        for (before, after) in zip(readings, readings.dropFirst()) where after.at > before.at {
            guard let month = calendar.dateInterval(of: .month, for: after.at) else { continue }
            // 月初从零开始，不能把新月份的用量摊到上个月。
            let start = max(before.at, month.start)
            let initial = before.at < month.start ? 0 : before.used
            guard after.used >= initial else { continue }
            let amount = after.used - initial
            traffic.add(from: start, to: after.at, amount: amount)
            // 超出套餐的部分只算在越过上限以后的时段。
            let excess = max(after.used - max(initial, after.quota), 0)
            if excess > 0 {
                let crossing = after.at.addingTimeInterval(-after.at.timeIntervalSince(start) * excess / amount)
                extra.add(from: crossing, to: after.at, amount: excess)
            }
        }
        days = traffic.days
        perDay = traffic.perDay
        fees = zip(traffic.days, extra.days).map { day, over in
            let fee = NetworkUsage.dailyFee(on: day.date) + (over.used ?? 0) * NetworkUsage.extraFeePerGB
            return DailyUse.Day(date: day.date, used: day.used == nil ? nil : fee)
        }
    }

    static func text(_ gb: Double) -> String {
        gb < 1 ? String(format: "%.0f MB", gb * 1024) : String(format: "%.2f GB", gb)
    }
}
