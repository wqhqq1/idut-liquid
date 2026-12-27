/// 首页上的卡片，用户可以自己加减和排序。
enum HomeCard: String, CaseIterable, Identifiable, Sendable {
    case trends, today, balance, exams, network, electricity, sports, services

    var id: String { rawValue }

    var title: String {
        switch self {
        case .trends: "用量与支出"
        case .today: "今日课程"
        case .balance: "玉兰卡"
        case .exams: "考试"
        case .network: "校园网"
        case .electricity: "电费"
        case .sports: "体育打卡"
        case .services: "常用服务"
        }
    }

    var symbol: String {
        switch self {
        case .trends: "chart.bar.fill"
        case .today: "calendar"
        case .balance: "creditcard.fill"
        case .exams: "pencil.and.list.clipboard"
        case .network: "wifi"
        case .electricity: "bolt.fill"
        case .sports: "figure.run"
        case .services: "square.grid.2x2.fill"
        }
    }

    /// 内容少，两张挨着时可以并排。
    var isHalf: Bool { self == .balance || self == .exams }

    /// 自带标题的一整段，和别的卡片之间要隔得开一些。
    var isSection: Bool { self == .today || self == .services }

    /// 按顺序排成一行一行，挨着的两张小卡片放在同一行。
    static func rows(_ cards: [HomeCard]) -> [[HomeCard]] {
        cards.reduce(into: []) { rows, card in
            if card.isHalf, let last = rows.last, last.count == 1, last[0].isHalf { rows[rows.count - 1].append(card) } else { rows.append([card]) }
        }
    }

    /// 宽屏分左右两栏：有课程就让它独占左边，没有就左右轮着放。
    static func columns(_ cards: [HomeCard]) -> [[[HomeCard]]] {
        if cards.contains(.today) { return [[[.today]], rows(cards.filter { $0 != .today })].filter { !$0.isEmpty } }
        let rows = rows(cards)
        return [0, 1].map { side in rows.enumerated().filter { $0.offset % 2 == side }.map(\.element) }.filter { !$0.isEmpty }
    }

    /// 存下来的名单。以后改名或删掉的卡片读不出来，跳过就好。
    static func parse(_ names: [String]?) -> [HomeCard] {
        guard let names else { return allCases }
        return names.reduce(into: []) { found, name in if let card = HomeCard(rawValue: name), !found.contains(card) { found.append(card) } }
    }

    /// 名单是以前存的，后来新做的卡片补进去一次，放在相近的那张后面。以后用户移走了就不再补。
    static func adding(_ new: HomeCard, after near: HomeCard, to cards: [HomeCard]) -> [HomeCard] {
        guard !cards.contains(new) else { return cards }
        var cards = cards
        cards.insert(new, at: cards.firstIndex(of: near).map { $0 + 1 } ?? cards.count)
        return cards
    }
}
