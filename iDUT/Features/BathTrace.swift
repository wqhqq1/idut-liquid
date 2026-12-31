import Foundation

/// 专用记录只保留公开查询的字段结构和少量计数。未知字段不输出原值，也不保存原始密文。
enum BathTrace {
    static let queries: Set<String> = [
        "/bathroom/getBathroomInfo", "/bathroom/getBuildBathroom",
        "/bathroom/getBusinessHoursReminder", "/bathroom/getbusinessDate"
    ]

    static func packet(_ text: String, envelope: CardEnvelope) -> String? {
        let parts = text.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        guard let first = parts.first else { return nil }
        let header = first.split(separator: " ", maxSplits: 1)
        guard header.count == 2, header[0].uppercased() == "POST" || Int(header[0]) != nil,
              let url = URL(string: String(header[1]), relativeTo: URL(string: "https://card.m.dlut.edu.cn")),
              url.scheme == "https", url.host == "card.m.dlut.edu.cn", queries.contains(url.path) else { return nil }
        let title = "\(header[0]) \(url.path)"
        guard parts.count == 2 else { return title }
        var body = String(parts[1])
        if body.hasPrefix("内容：") { body.removeFirst(3) }
        guard let root = JSON(text: body), let value = root.raw else { return title + "\n未识别到 JSON" }
        let content: Any
        if root.has("datajson") {
            guard let plain = envelope.openBody(body), let data = JSON(text: plain)?.raw else { return title + "\n未能读取数据结构" }
            content = data
        } else { content = value }
        return title + "\n" + (JSON.encode(sample(content, key: "", depth: 0)) ?? "未能读取数据结构")
    }

    /// 留下计数节点的样式和文字，不保存房间、楼名、输入框或 HTML。
    static func list(_ text: String) -> String {
        text.prefix(4000).split(separator: "\n").compactMap { line -> String? in
            let parts = line.split(separator: " ")
            let classes = parts.prefix { $0.hasPrefix("br-") && $0.allSatisfy { $0.isASCII && ($0.isLetter || $0 == "-") } }
            guard !classes.isEmpty else { return nil }
            let value = parts.dropFirst(classes.count).joined(separator: " ")
            let safe = value.range(of: #"^[0-9 全部总计合数量用使可已未在设备个台人间位男女浴洗闲空余剩置忙碌着正常暂停故障离线在线淋花洒水控制中开放：:（）()/]+$"#, options: .regularExpression) != nil
            return classes.joined(separator: " ") + (safe ? " " + value : "")
        }.joined(separator: "\n")
    }

    private static func sample(_ value: Any, key: String, depth: Int) -> Any {
        guard depth < 9 else { return "…" }
        if let object = value as? [String: Any] {
            var result: [String: Any] = [:]
            for (field, entry) in object where field.range(of: #"^[A-Za-z_][A-Za-z_0-9]{0,55}$"#, options: .regularExpression) != nil {
                result[field] = sample(entry, key: field.lowercased(), depth: depth + 1)
            }
            return result
        }
        if let list = value as? [Any] {
            return list.prefix(3).map { sample($0, key: key, depth: depth + 1) }
        }
        if value is NSNull { return NSNull() }
        let string = JSON(value).string ?? ""
        let metric = #"^(?:free|idle|vacant|empty|use|used|surplus|available|remain|total|all|sum|device|online|offline|busy|bath|bathroom|open|business|sex|state|status|count|num|flag|number|qty|[0-9_])+$"#
        if key.range(of: metric, options: .regularExpression) != nil,
           !string.isEmpty, string.count <= 3, string.allSatisfy(\.isNumber) { return value }
        if ["营业中", "休息中", "暂停营业", "未营业", "已关闭", "男浴", "女浴"].contains(string) { return string }
        if ["businessopentime", "businessclosetime"].contains(key),
           string.range(of: #"^\d{1,2}:\d{2}(:\d{2})?$"#, options: .regularExpression) != nil { return string }
        if value is NSNumber { return "〔数值〕" }
        return "〔字符串\(string.count)位〕"
    }
}
