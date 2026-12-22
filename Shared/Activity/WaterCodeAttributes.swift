import ActivityKit
import Foundation

/// 用水码的实时活动。码本身放在状态里，换了新码可以直接更新。
struct WaterCodeAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var code: WaterCode
    }
}
