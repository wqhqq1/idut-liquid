import Foundation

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

    /// 宽屏优先把课程和图表并排，卡片较多时把末尾几行放到课程下方。
    static func columns(_ cards: [HomeCard]) -> [[[HomeCard]]] {
        if cards.contains(.today) {
            let rest = rows(cards.filter { $0 != .today })
            let extra = max(0, (rest.count - 1) / 2)
            return [[[.today]] + Array(rest.suffix(extra)), Array(rest.dropLast(extra))].filter { !$0.isEmpty }
        }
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

/// 以卡片实际能用的宽度计算列边界。折痕的坐标已包含系统留白，左右栏可以不等宽。
struct HomeColumn {
    var x: CGFloat
    var width: CGFloat
    var rows: [[HomeCard]]

    static func arrange(_ cards: [HomeCard], width: CGFloat, accessibility: Bool, fold: CGRect?) -> [Self] {
        guard !cards.isEmpty else { return [] }
        let groups = HomeCard.columns(cards)
        let left = fold?.minX ?? (width - 20) / 2
        let right = fold?.maxX ?? (width + 20) / 2
        if groups.count == 2, !accessibility, min(left, width - right) >= 320 {
            return [Self(x: 0, width: left, rows: groups[0]),
                    Self(x: right, width: width - right, rows: groups[1])]
        }
        // 只有一张卡片、大字号或分屏时，优先选能放下完整内容的一侧。
        let all = accessibility || width < 290 ? cards.map { [$0] } : HomeCard.rows(cards)
        if fold != nil, left > 0, right < width, max(left, width - right) >= 290 {
            return [left >= width - right ? Self(x: 0, width: left, rows: all)
                                         : Self(x: right, width: width - right, rows: all)]
        }
        return [Self(x: 0, width: width, rows: all)]
    }
}
