import Foundation

/// 从小组件和灵动岛跳回应用的地址。
enum AppLink: String, CaseIterable, Sendable {
    case timetable, card, payCode, waterCode, sports, network, recharge, networkFee, electricity, electricityFee

    static let scheme = "idut"

    var url: URL { URL(string: "\(Self.scheme)://\(rawValue)")! }

    init?(_ url: URL) {
        guard url.scheme == Self.scheme, let host = url.host() ?? url.host,
              let match = Self.allCases.first(where: { $0.rawValue.lowercased() == host.lowercased() }) else { return nil }
        self = match
    }
}
