import Foundation

/// 小组件上的用水码按钮现在该是什么样子。
enum WaterCodeStatus: Equatable, Sendable {
    /// 浴室停用，几点再开放。
    case closed(until: String)
    case ready(WaterCode)
    /// 刚才没成功。
    case failed
    case available

    static let failureLasts: TimeInterval = 10 * 60

    init(_ snapshot: WidgetSnapshot?, at now: Date) {
        let bathroom = snapshot?.bathroom ?? .usual
        if bathroom.closedNotice(at: now) != nil {
            self = .closed(until: bathroom.opensAt)
        } else if let code = snapshot?.waterCode, code.isValid(at: now) {
            self = .ready(code)
        } else if let failed = snapshot?.waterFailedAt, now.timeIntervalSince(failed) < Self.failureLasts, now >= failed {
            self = .failed
        } else {
            self = .available
        }
    }

    /// 接下来一天里样子会变的时刻：开放、停用、零点，和“没成功”该收起的时候。
    static func changes(_ snapshot: WidgetSnapshot?, after now: Date) -> [Date] {
        let bathroom = snapshot?.bathroom ?? .usual, tomorrow = WaterCode.endOfDay(now)
        let clocks = [now, tomorrow].flatMap { day in [bathroom.opensAt, bathroom.closesAt].compactMap { Bathroom.moment($0, on: day) } }
        let others = [tomorrow, snapshot?.waterCode?.expiresAt, snapshot?.waterFailedAt?.addingTimeInterval(failureLasts)].compactMap { $0 }
        return Set(clocks + others).filter { $0 > now }.sorted()
    }

    /// 按钮上的字，尽量短。
    var title: String {
        switch self {
        case .closed(let time): "\(time) 开放"
        case .ready(let code): code.spaced
        case .failed: "没成功，再试"
        case .available: "用水码"
        }
    }

    var canPress: Bool { if case .closed = self { false } else { true } }
}
