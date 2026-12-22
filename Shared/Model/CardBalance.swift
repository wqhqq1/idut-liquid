import Foundation

struct CardBalance: Codable, Equatable, Sendable {
    /// 只含数字的金额文本，例如 86.50。
    var amount: String
    /// 学校给的更新时间，可能没有。
    var reportedAt: String?
}
