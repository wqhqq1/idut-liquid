import Foundation

struct CardBalance: Codable, Equatable, Sendable {
    /// 只含数字的金额文本，例如 86.50。
    var amount: String
    /// 学校给的更新时间，可能没有。
    var reportedAt: String?

    /// 解析玉兰卡接口。移植自 my-dut（GPL-3.0）的 data/CardRepository.kt。
    static func parse(_ text: String) -> CardBalance? {
        guard let root = JSON(text: text), (root["errcode"].int ?? 0) == 0 else { return nil }
        let items = root["data"].array ?? (root["data"].object != nil ? [root["data"]] : [])
        let chosen = items.first { item in
            let title = item["title"].string ?? ""
            return title.contains("余额") || title.contains("玉兰")
        } ?? items.first
        guard let chosen, let raw = chosen["value"].string,
              let amount = TimetableParser.firstGroup(
                #"(-?\d+(?:\.\d{1,2})?)"#, in: raw.replacingOccurrences(of: ",", with: "")
              )
        else { return nil }
        return CardBalance(amount: amount, reportedAt: chosen.firstString("last_time", "lastTime", "update_time", "time"))
    }
}
