import ActivityKit
import Foundation

/// 一节课的实时活动：课前到点自己出现，下课一分钟后收掉。内容都是定好的，时间由系统自己走。
struct ClassAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// 已经开始上课，灵动岛上改显示离下课还有多久。
        var hasBegun = false
    }

    var alert: ClassAlert
}

/// 0.8.4 用它在下课一分钟后叫醒应用，应用睡着时叫不醒，会留下一个黑条。现在不用了，只留着名字好把那时排下的取消掉。
struct ClassEndAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {}

    var alert: ClassAlert
}
