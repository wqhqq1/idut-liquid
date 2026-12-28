import Foundation

/// 一天里的四段光线，决定首页海面的颜色。
enum DayPhase: CaseIterable, Sendable {
    case dawn, day, dusk, night

    init(_ date: Date) {
        switch SchoolCalendar.calendar.component(.hour, from: date) {
        case 5..<8: self = .dawn
        case 8..<16: self = .day
        case 16..<19: self = .dusk
        default: self = .night
        }
    }

    static func greeting(_ date: Date) -> String {
        switch SchoolCalendar.calendar.component(.hour, from: date) {
        case 5..<9: "早上好"
        case 9..<12: "上午好"
        case 12..<14: "中午好"
        case 14..<18: "下午好"
        case 18..<23: "晚上好"
        default: "夜深了"
        }
    }
}

/// 只计真正退入后台的时间。控制中心等短暂失焦不触发重播。
struct ChartReplay {
    static let interval: TimeInterval = 5 * 60
    private var backgroundAt: Date?
    private(set) var cycle = 0

    mutating func leave(at now: Date) {
        if backgroundAt == nil { backgroundAt = now }
    }

    mutating func resume(at now: Date) {
        defer { backgroundAt = nil }
        if let backgroundAt, now.timeIntervalSince(backgroundAt) >= Self.interval { cycle += 1 }
    }
}

/// 离开时停在最后看到的时刻，回来时沿校历向前走，最多经过一次昼夜。
struct SkyJourney: Sendable {
    let previous: Date
    var start: Date?
    var duration: TimeInterval = 0

    init(pausedAt date: Date) { previous = date }

    init(from previous: Date, to now: Date, reduceMotion: Bool) {
        let elapsed = max(0, now.timeIntervalSince(previous))
        let span = elapsed.truncatingRemainder(dividingBy: 86400)
        self.previous = now.addingTimeInterval(-span)
        start = now
        if !reduceMotion && elapsed >= ChartReplay.interval {
            duration = min(2.4, 0.85 + span / 28800)
        }
    }

    func date(at now: Date) -> Date {
        guard let start else { return previous }
        let elapsed = max(0, now.timeIntervalSince(start))
        guard elapsed < duration else { return now }
        let t = elapsed / duration
        return previous.addingTimeInterval(now.timeIntervalSince(previous) * t * t * (3 - 2 * t))
    }
}

/// 日月沿弧线升落。用连续的时间计算位置，跨越整点时不跳变。
struct SkyMoment: Sendable {
    let from: DayPhase
    let to: DayPhase
    let blend: Double
    let x: Double
    let altitude: Double
    let moon: Bool

    var night: Double { (from == .night ? 1 - blend : 0) + (to == .night ? blend : 0) }

    init(hour: Double) {
        let colors: (DayPhase, DayPhase, Double)
        switch hour {
        case 4.5..<6: colors = (.night, .dawn, (hour - 4.5) / 1.5)
        case 6..<9: colors = (.dawn, .day, (hour - 6) / 3)
        case 9..<15.5: colors = (.day, .day, 0)
        case 15.5..<18: colors = (.day, .dusk, (hour - 15.5) / 2.5)
        case 18..<19.5: colors = (.dusk, .night, (hour - 18) / 1.5)
        default: colors = (.night, .night, 0)
        }
        (from, to, blend) = colors
        moon = hour < 5 || hour >= 19
        let progress = moon ? (hour < 5 ? hour + 5 : hour - 19) / 10 : (hour - 5) / 14
        // 初升时沿海平线向右移动。升到文字高度前让出左侧，最高点留在工具栏下方。
        x = 0.27 + 0.62 * (0.20 * progress + 0.80 * (1 - pow(1 - progress, 18)))
        altitude = 1.13 - 0.58 * pow(max(0, sin(.pi * progress)), 0.66)
    }

    init(date: Date) {
        let local = date.timeIntervalSince1970 + Double(SchoolCalendar.timeZone.secondsFromGMT(for: date))
        let seconds = local.truncatingRemainder(dividingBy: 86400)
        self.init(hour: (seconds < 0 ? seconds + 86400 : seconds) / 3600)
    }

    /// 欢迎页保留原先的固定构图。
    init(still phase: DayPhase) {
        from = phase
        to = phase
        blend = 0
        x = phase == .dawn ? 0.3 : 0.76
        altitude = phase == .dawn ? 0.92 : phase == .dusk ? 0.95 : 0.34
        moon = phase == .night
    }
}
