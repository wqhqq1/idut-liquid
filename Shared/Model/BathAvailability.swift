import Foundation

struct BathArea: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
}

/// 一个浴室有时分别列出男浴、女浴，两边不能合在一起。
struct BathHall: Equatable, Sendable {
    var name: String
    var section: String?
    var status: String?
    var free: Int?
    var total: Int?
    /// 学校改版、只给了文字时，原样保留这一行。
    var detail: String?

    var title: String {
        guard let section, !name.contains(section) else { return name }
        return "\(name) · \(section)"
    }

    var isClosed: Bool {
        guard let status else { return false }
        return ["未营业", "休息", "暂停", "关闭", "停业", "未开放", "不营业", "已闭", "维护", "已打烊", "停用", "非营业", "已结束", "未开启", "停水", "检修"].contains(where: status.contains)
    }

    var available: Int? {
        guard !isClosed, total != 0, let free, free >= 0, free <= (total ?? Int.max) else { return nil }
        return free
    }

    func reading(at date: Date?) -> BathReading {
        BathReading(name: title, free: available, total: total, status: status, isClosed: isClosed, readAt: date)
    }
}

/// 只把公共浴室的摘要交给实时活动，不带房间号、校方编号和登录信息。
struct BathReading: Codable, Hashable, Sendable {
    var name: String
    var free: Int?
    var total: Int?
    var status: String?
    var isClosed: Bool
    var readAt: Date?

    /// 实时活动显示占用情况，浴室列表继续用学校返回的空位数。
    var occupancy: (used: Int, total: Int, fraction: Double)? {
        guard !isClosed, let free, let total, total > 0, (0...total).contains(free) else { return nil }
        let used = total - free
        return (used, total, Double(used) / Double(total))
    }

    var occupancyText: String {
        if isClosed { return status ?? "未开放" }
        guard let values = occupancy else { return "占用数未知" }
        return "占用 \(values.used)/\(values.total)"
    }

    var summary: String {
        if isClosed { return status ?? "未开放" }
        guard let free else { return "空位数未知" }
        if free == 0 { return "暂无空位" }
        return "空余 \(free) 位"
    }

    func needsUpdate(at now: Date) -> Bool { readAt.map { now.timeIntervalSince($0) >= 60 } ?? true }
}

/// 只在应用的本地缓存里保存。区号和浴室名一起匹配，避免切换校区后串楼。
struct BathChoice: Codable, Equatable, Sendable {
    var area: BathArea
    var title: String
}

struct Dormitory: Codable, Equatable, Sendable {
    var room = ""
    var bath: BathChoice?

    /// 电费地址可能还包含楼层和门牌号，只认紧邻楼栋单位的数字。
    static func building(in address: String) -> Int? {
        let text = address.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? address
        let pattern = #"(?<![0-9])([0-9]{1,3})\s*(?:号|#)?\s*(?:学生公寓|公寓楼?|宿舍楼?|楼|舍|栋)"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let part = Range(match.range(at: 1), in: text) else { return nil }
        return Int(text[part])
    }

    /// 凌水主校区包含西山、北山和西部校区，单凭校区号无法区分它们。
    static func area(in areas: [BathArea], room: String, campus: String?) -> BathArea? {
        for part in ["西山", "北山", "西部", "开发区", "盘锦"] where room.contains(part) {
            return areas.only { $0.name.contains(part) }
        }
        let label = ["E001": "开发区", "E003": "盘锦"][campus ?? ""]
        return label.flatMap { part in areas.only { $0.name.contains(part) } }
    }
}

struct BathReport: Equatable, Sendable {
    var areas: [BathArea]
    var area: BathArea
    var halls: [BathHall]
    var readAt: Date

    func recommendation(for room: String, campus: String?) -> BathHall? {
        guard Dormitory.area(in: areas, room: room, campus: campus)?.id == area.id,
              let building = Dormitory.building(in: room) else { return nil }
        return halls.only { Dormitory.building(in: $0.name) == building }
    }

    func reading(for choice: BathChoice) -> BathReading? {
        guard area.id == choice.area.id else { return nil }
        return halls.only { $0.title == choice.title }?.reading(at: readAt)
    }
}

private extension Array {
    func only(where matches: (Element) -> Bool) -> Element? {
        let hits = filter(matches)
        return hits.count == 1 ? hits[0] : nil
    }
}
