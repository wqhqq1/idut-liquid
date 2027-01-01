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

    /// 月初学校可能先返回上月的累计数，稍后才真正清零。按月回看，舍弃被后续
    /// 较小读数推翻的高值。先修正序列，再计算日均和超额费，旧缓存也能自动修正。
    private static func corrected(_ readings: [TrafficReading], through now: Date) -> [TrafficReading] {
        let calendar = SchoolCalendar.calendar
        var kept: [TrafficReading] = []
        for reading in readings.reversed() where reading.at <= now {
            if let next = kept.last {
                guard reading.at < next.at else { continue }
                if reading.used > next.used, calendar.isDate(reading.at, equalTo: next.at, toGranularity: .month) { continue }
            }
            kept.append(reading)
        }
        return kept.reversed()
    }

    init(_ readings: [TrafficReading], now: Date, count: Int = 14) {
        var traffic = DailyUse(now: now, count: count), extra = traffic
        let calendar = SchoolCalendar.calendar
        let readings = Self.corrected(readings, through: now)
        for (index, after) in readings.enumerated() {
            guard let month = calendar.dateInterval(of: .month, for: after.at) else { continue }
            let before = index == 0 ? nil : readings[index - 1]
            let start: Date, initial: Double
            if let before, before.at >= month.start {
                (start, initial) = (before.at, before.used)
            } else {
                let firstDay = calendar.isDate(after.at, inSameDayAs: month.start)
                // 没有月初基准时不猜以前每天的用量。月初仍原样返回上月非零值时先等清零。
                guard before != nil || firstDay else { continue }
                if firstDay, after.used > 0, before?.used == after.used { continue }
                (start, initial) = (month.start, 0)
            }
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
