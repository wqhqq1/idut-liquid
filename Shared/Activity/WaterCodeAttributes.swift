import ActivityKit
import Foundation

/// 用水码的实时活动。码本身放在状态里，换了新码可以直接更新。
struct WaterCodeAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var code: WaterCode
        /// 什么时候放上去的。旧版本放的没有这一项。
        var since: Date?
        /// 只放选定浴室的公共读数，旧版的活动没有这一项。
        var bath: BathReading?
    }
}
