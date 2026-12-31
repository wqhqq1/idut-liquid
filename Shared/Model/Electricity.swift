import Foundation

/// 宿舍的剩余电量，单位是度。
struct Electricity: Codable, Equatable, Sendable {
    var left: String
    /// 学校的校区编号，下次直接问这个校区。
    var campus: String
    /// 哪间宿舍。只在应用里显示，不交给小组件。
    var room: String?
    var readAt: Date
    /// 只取学校明确返回的楼栋，不能从门牌号或楼层推算。
    var building: String?

    var degrees: Double { Double(left) ?? 0 }

    func isDue(at now: Date) -> Bool { now.timeIntervalSince(readAt) >= WidgetSnapshot.refreshInterval - 60 }

    /// 100 以上不带小数，免得太长。
    static func text(_ degrees: Double) -> String { String(format: abs(degrees) >= 99.95 ? "%.0f" : "%.1f", degrees) }
}

/// 某个时刻读到的剩余电量。
struct PowerReading: Codable, Equatable, Sendable {
    var at: Date
    var left: Double
}

/// 每天用了多少电。学校只给剩余电量，用量要拿自己记下的读数算。
struct PowerUse: Equatable, Sendable {
    var days: [DailyUse.Day]
    var perDay: Double?

    init(_ readings: [PowerReading], now: Date, count: Int = 7) {
        var use = DailyUse(now: now, count: count)
        for (before, after) in zip(readings, readings.dropFirst()) {
            // 变多是充了电，那段时间用了多少看不出来，算没用。
            use.add(from: before.at, to: after.at, amount: max(before.left - after.left, 0))
        }
        days = use.days
        perDay = use.perDay
    }

    /// 照最近的用法，还够几天。几乎没用电时说不准，为空。
    func daysLeft(_ degrees: Double) -> Int? {
        guard let perDay, perDay >= 0.05 else { return nil }
        return min(Int(max(degrees, 0) / perDay), 999)
    }
}

/// 应用和小组件都会往里记读数，放在共用的地方。
struct PowerLog: Sendable {
    static let keeps: TimeInterval = 15 * 86400

    private let file: ReadingFile<PowerReading>

    init(folder: URL? = ReadingFile<PowerReading>.folder) {
        file = ReadingFile(file: folder?.appendingPathComponent("local.idut.power.json"))
    }

    func load() -> [PowerReading] { file.load() }

    func add(_ power: Electricity) {
        guard let left = Double(power.left) else { return }
        file.save(Self.adding(PowerReading(at: power.readAt, left: left), to: load()))
    }

    func clear() { file.clear() }

    /// 一小时里记好几次时，只要电是一直往下走的，留头尾两次就够算用量。
    static func adding(_ reading: PowerReading, to old: [PowerReading]) -> [PowerReading] {
        guard old.last.map({ reading.at > $0.at }) ?? true else { return old }
        var readings = old.filter { reading.at.timeIntervalSince($0.at) <= keeps }
        if readings.count >= 2 {
            let (first, second) = (readings[readings.count - 2], readings[readings.count - 1])
            if reading.at.timeIntervalSince(first.at) < 3600, first.left >= second.left, second.left >= reading.left { readings.removeLast() }
        }
        return readings + [reading]
    }
}
