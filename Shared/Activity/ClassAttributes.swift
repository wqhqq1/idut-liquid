import ActivityKit
import Foundation

/// 一节课的实时活动：课前到点自己出现，下课收掉。内容都是定好的，时间由系统自己走。
struct ClassAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// 已经开始上课，灵动岛上改显示离下课还有多久。
        var hasBegun = false
    }

    var alert: ClassAlert
}
