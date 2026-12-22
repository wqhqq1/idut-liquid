import Foundation

/// 本学期体育打卡（健身长跑）的次数。
struct SportsCount: Codable, Equatable, Sendable {
    /// 算进要求里的次数。
    var done: Int
    var required = usualRequired
    /// 下面三项是组成，学校没给时为空。
    var runs: Int?
    var clubs: Int?
    var contests: Int?
    var readAt: Date

    static let usualRequired = 30
    /// 体育社团和体育竞赛各自最多能抵这么多次。
    static let largestCredit = 10

    var left: Int { max(required - done, 0) }
    var isFinished: Bool { left == 0 }
    var progress: Double { required > 0 ? min(Double(done) / Double(required), 1) : 0 }
    var leftText: String { isFinished ? "这学期已完成" : "还差 \(left) 次" }

    /// 到期了，可以再读一次。
    func isDue(at now: Date) -> Bool { now.timeIntervalSince(readAt) >= WidgetSnapshot.refreshInterval - 60 }
}
