import Foundation

/// 小组件上的用水码按钮按下去没成功时的一句说明。只写一分钟，然后变回“用水码”。
struct WaterNotice: Codable, Equatable, Sendable {
    var text: String
    var at: Date

    static let lasts: TimeInterval = 60

    var endsAt: Date { at.addingTimeInterval(Self.lasts) }

    func text(at now: Date) -> String? { now >= at && now < endsAt ? text : nil }
}
