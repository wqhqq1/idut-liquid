import ActivityKit
import Foundation

/// 一节课的实时活动：课前到点自己出现，下课收掉。内容都是定好的，时间由系统自己走。
struct ClassAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// 已经开始上课，灵动岛上改显示离下课还有多久。
        var hasBegun = false
        /// 约好了下课一分钟后来收，这一分钟里写着“下课了”。没约的一下课就清空。
        var staysAfterEnd: Bool?
    }

    var alert: ClassAlert
}

/// 下课一分钟后才出现的实时活动。系统放它上岛时会叫醒应用，应用趁机把刚下课的那节收掉，再收掉它自己。
struct ClassEndAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {}

    var alert: ClassAlert
}
