import Foundation

extension CardBalance {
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
