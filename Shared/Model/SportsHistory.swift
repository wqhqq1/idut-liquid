import Foundation

/// 读一次打卡次数的经过：走到了哪一步、各用了多久、最后成没成。
///
/// 只记步骤的名字和时间，不记次数、学号和任何凭据。页面地址去掉参数，长串的数字和字母也抹掉。
struct SportsAttempt: Codable, Equatable, Identifiable, Sendable {
    struct Step: Codable, Equatable, Sendable {
        var after: TimeInterval
        var text: String
    }

    var at: Date
    var steps: [Step] = []
    /// 没读到时的原因，读到了就是空的。
    var problem: String?
    var isDone = false

    var id: Date { at }

    mutating func mark(_ text: String, at now: Date = .now) {
        steps.append(Step(after: max(0, now.timeIntervalSince(at)), text: text))
    }

    /// 网页停在了哪里。只留主机名和页面名。
    static func place(_ url: URL?) -> String {
        guard let url, let host = url.host else { return "空白页" }
        let page = url.fragment.map { "#" + $0 } ?? url.path
        let plain = page.prefix { $0 != "?" && $0 != "&" && $0 != "=" }
        let masked = String(plain).replacingOccurrences(of: "[0-9A-Za-z_-]{16,}|[0-9]{5,}", with: "…", options: .regularExpression)
        return host + (masked.hasPrefix("/") ? "" : " ") + masked
    }
}

/// 最近几次读取的经过，新的在前。
struct SportsHistory: Codable, Equatable, Sendable {
    static let capacity = 30
    var attempts: [SportsAttempt] = []

    mutating func add(_ attempt: SportsAttempt) { attempts = Array(([attempt] + attempts).prefix(Self.capacity)) }
}
