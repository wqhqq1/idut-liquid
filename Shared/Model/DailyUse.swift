import Foundation

/// 两次读数之间按时间均摊。没有覆盖到的日期和确实没用分开表示。
struct DailyUse: Equatable, Sendable {
    struct Day: Identifiable, Equatable, Sendable {
        var date: Date
        var used: Double?
        var id: Date { date }
    }

    /// 两柱之间按中点划分，手指移出图表时停在最边上的一天。
    static func selection(in days: [Day], x: CGFloat, width: CGFloat, spacing: CGFloat) -> Date? {
        guard !days.isEmpty, width > 0 else { return nil }
        let step = (width + spacing) / CGFloat(days.count)
        let index = Int((min(max(x, 0), width) + spacing / 2) / step)
        return days[min(index, days.count - 1)].date
    }

    private(set) var days: [Day]
    private let tomorrow: Date
    private var seconds: TimeInterval = 0

    init(now: Date, count: Int) {
        let calendar = SchoolCalendar.calendar, today = calendar.startOfDay(for: now)
        tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? now
        days = (0..<count).reversed().compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: today).map { Day(date: $0) }
        }
    }

    mutating func add(from start: Date, to end: Date, amount: Double) {
        let span = end.timeIntervalSince(start)
        guard span > 0 else { return }
        for index in days.indices.reversed() {
            let day = days[index].date
            if day >= end { continue }
            let next = index + 1 < days.count ? days[index + 1].date : tomorrow
            if next <= start { break }
            let shared = min(end, next).timeIntervalSince(max(start, day))
            days[index].used = (days[index].used ?? 0) + amount * shared / span
            seconds += shared
        }
    }

    var perDay: Double? {
        seconds >= 0.75 * 86400 ? days.compactMap(\.used).reduce(0, +) / seconds * 86400 : nil
    }
}

/// 应用和小组件共用，只在本机保存。
struct ReadingFile<Reading: Codable>: Sendable {
    let file: URL?

    /// 自签名没有应用组时，至少让应用自己能记读数。
    static var folder: URL? {
        #if os(iOS)
        return SharedStore.container ?? (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
        #else
        return nil
        #endif
    }

    func load() -> [Reading] {
        guard let file, let data = try? Data(contentsOf: file) else { return [] }
        return (try? JSONDecoder().decode([Reading].self, from: data)) ?? []
    }

    func save(_ readings: [Reading]) {
        guard let file, let data = try? JSONEncoder().encode(readings) else { return }
        try? data.write(to: file, options: SharedStore.writing)
    }

    func clear() { if let file { try? FileManager.default.removeItem(at: file) } }
}
