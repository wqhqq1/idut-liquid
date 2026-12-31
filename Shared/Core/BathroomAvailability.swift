import Foundation

/// 浴室查询与用水码申请是两个入口。这里仅发送查询，不读取或创建订单。
extension SchoolClient {
    func bathReport(areaID: String?, room: String, campus: String?) async throws -> BathReport? {
        let info = try await replyFromCard("/bathroom/getBathroomInfo", [:])
        guard let areas = BathParser.areas(info) else { return nil }
        let area = try BathParser.choose(areas, id: areaID, room: room, campus: campus)
        try Task.checkCancellation()
        let reply = try await replyFromCard("/bathroom/getBuildBathroom", ["areacode": area.id])
        guard let halls = BathParser.halls(reply, area: area, areas: areas) else { return nil }
        return BathReport(areas: areas, area: area, halls: halls, readAt: now())
    }
}

extension CardPass {
    var bathURL: URL? {
        let query = FormEncoding.query([("openid", openID), ("displayflag", "1"), ("id", "81")])
        return URL(string: "https://card.m.dlut.edu.cn/waterpage/openMBathroomDevice?" + query)
    }
}

enum BathParser {
    static func choose(_ areas: [BathArea], id: String?, room: String, campus: String?) throws -> BathArea {
        if let id {
            guard let match = areas.first(where: { $0.id == id }) else {
                throw SchoolError.unavailable("原来的区域已不在列表中，请重新选择浴室")
            }
            return match
        }
        guard let first = areas.first else { throw SchoolError.unavailable("未读取到浴室区域，请稍后重试") }
        return Dormitory.area(in: areas, room: room, campus: campus) ?? first
    }

    /// 卡系统有两种外层包装。结构不明确时交给校方页面读取，不以空数组或零个空位代替。
    private static func items(_ reply: JSON) -> [JSON]? {
        guard reply["success"].bool != false else { return nil }
        let root = reply["resultData"].exists ? reply["resultData"] : reply
        return root["data"].array ?? root["list"].array ?? root.array
    }

    static func areas(_ reply: JSON) -> [BathArea]? {
        guard let list = items(reply), !list.isEmpty else { return nil }
        var result: [BathArea] = []
        for item in list {
            guard let code = item.firstString("areacode", "areaCode"), let name = item.firstString("areaname", "areaName"),
                  !result.contains(where: { $0.id == code }) else { return nil }
            result.append(BathArea(id: code, name: name))
        }
        return result
    }

    private static func count(_ text: String?) -> Int? {
        guard let text, let n = Int(text), (0...100_000).contains(n) else { return nil }
        return n
    }

    static func halls(_ reply: JSON, area: BathArea, areas: [BathArea]) -> [BathHall]? {
        guard let list = items(reply), !list.isEmpty else { return nil }
        var result: [BathHall] = []
        for item in list {
            guard let name = item.firstString("bathroomname", "bathroomName", "buildname", "buildName") else { return nil }
            // 有的版本忽略陌生参数，始终返回第一个区域。切换后的归属不明确时再向页面核对。
            if let code = item.firstString("areacode", "areaCode") {
                guard code == area.id else { return nil }
            } else if let source = Dormitory.area(in: areas, room: name, campus: nil) {
                guard source.id == area.id else { return nil }
            } else if area.id != areas.first?.id {
                return nil
            }
            let total = count(item.firstString("total", "totalnum", "totalNum", "devicecount", "deviceCount", "devicenum", "deviceNum"))
            let free = count(item.firstString("free", "freenum", "freeNum", "freecount", "freeCount", "idlecount", "idleCount",
                                              "freetotal", "surplusnum", "surplusNum", "remaining"))
            let status = item.firstString("businessstatusname", "businessStatusName", "statusname", "statusName", "businessstatus", "status")
            // 数字状态的含义随卡系统而异，不能擅自把它当成营业中。
            guard let status, !status.isEmpty else { return nil }
            let section = item.firstString("sexname", "sexName")
            let hall = BathHall(name: name, section: section, status: status, free: free, total: total)
            let open = ["营业中", "开放中", "正常营业", "正常开放", "已开放"].contains(where: status.contains)
            guard hall.isClosed || (open && hall.available != nil) else { return nil }
            result.append(hall)
        }
        return result
    }

    /// 页面把标签和数字放在相邻的节点，有的数字在前，有的在后。只取有明确标签的值。
    static func hall(name: String, section: String?, status: String?, metrics: [String], detail: String) -> BathHall {
        let totalLabels = "全部|总数|总计|合计|总量|总位|总设备|总浴位|总位置|共"
        let freeLabels = "空余|空闲|空位|剩余|可用|空置|空着|闲置|可使用"
        func value(_ labels: String) -> Int? {
            let label = "(?:" + labels + ")" + #"(?:\s*(?:洗浴|淋浴|浴室|设备|位置|数量|浴位|花洒|个数|水控|总数|位|数|台|个))*"#
            let gap = #"[\s:：()（）]*"#
            let number = #"(?<![0-9])([0-9]{1,6})(?![0-9])"#
            let unit = #"\s*(?:个|台|位|间|人|套|处)?"#
            for text in metrics + [detail] {
                let nonempty = text.trimmingCharacters(in: .whitespacesAndNewlines)
                let numberFirst = nonempty.first?.isNumber == true
                let pattern = numberFirst ? number + unit + gap + label : label + gap + number
                guard let regex = try? NSRegularExpression(pattern: pattern),
                      let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                      let part = Range(match.range(at: 1), in: text) else { continue }
                return count(String(text[part]))
            }
            return nil
        }
        let total = value(totalLabels)
        let free = value(freeLabels)
        var item = BathHall(name: name, section: section, status: status, free: free, total: total)
        if (item.available == nil || total == nil) && !detail.isEmpty { item.detail = detail }
        return item
    }
}
