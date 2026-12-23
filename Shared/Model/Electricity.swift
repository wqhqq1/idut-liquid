import Foundation

/// 宿舍的剩余电量，单位是度。
struct Electricity: Codable, Equatable, Sendable {
    var left: String
    /// 学校的校区编号，下次直接问这个校区。
    var campus: String
    /// 哪间宿舍。只在应用里显示，不交给小组件。
    var room: String?
    var readAt: Date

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
    struct Day: Identifiable, Equatable, Sendable {
        var date: Date
        /// 那天还没开始记时为空。
        var used: Double?
        var id: Date { date }
    }

    /// 从早到晚，最后一个是今天。
    var days: [Day]
    /// 平均每天用多少。记了不到大半天时看不出来，为空。
    var perDay: Double?

    init(_ readings: [PowerReading], now: Date, count: Int = 7) {
        let calendar = SchoolCalendar.calendar, today = calendar.startOfDay(for: now)
        let starts = (0..<count).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
        var used = [Double](repeating: 0, count: starts.count), seen = [TimeInterval](repeating: 0, count: starts.count)
        for (before, after) in zip(readings, readings.dropFirst()) where after.at > before.at {
            // 变多是充了电，那段时间用了多少看不出来，算没用。
            let drop = max(before.left - after.left, 0), span = after.at.timeIntervalSince(before.at)
            for (index, start) in starts.enumerated() {
                let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start
                let shared = min(after.at, end).timeIntervalSince(max(before.at, start))
                guard shared > 0 else { continue }
                used[index] += drop * shared / span
                seen[index] += shared
            }
        }
        days = zip(starts, zip(used, seen)).map { Day(date: $0, used: $1.1 > 0 ? $1.0 : nil) }
        let total = seen.reduce(0, +)
        perDay = total >= 0.75 * 86400 ? used.reduce(0, +) / total * 86400 : nil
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

    private let file: URL?

    init(folder: URL? = SharedStore.container) { file = folder?.appendingPathComponent("local.idut.power.json") }

    func load() -> [PowerReading] {
        guard let file, let data = try? Data(contentsOf: file) else { return [] }
        return (try? JSONDecoder().decode([PowerReading].self, from: data)) ?? []
    }

    func add(_ power: Electricity) {
        guard let file, let left = Double(power.left) else { return }
        let readings = Self.adding(PowerReading(at: power.readAt, left: left), to: load())
        guard let data = try? JSONEncoder().encode(readings) else { return }
        try? data.write(to: file, options: SharedStore.writing)
    }

    func clear() { if let file { try? FileManager.default.removeItem(at: file) } }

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
