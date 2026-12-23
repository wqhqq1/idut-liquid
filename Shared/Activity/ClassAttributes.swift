import ActivityKit
import Foundation

/// 一节课的实时活动：课前到点自己出现，下课一分钟后收掉。内容都是定好的，时间由系统自己走。
struct ClassAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// 应用在上课时被叫醒过，下一次过期就是下课。
        var hasBegun = false
        /// 应用在下课后被叫醒，已经知道下课了。
        var isOver: Bool?

        /// 系统只会在一个约好的时间告诉灵动岛“过期了”。先约在上课那一刻，准时从橙色换成蓝色；
        /// 上课后应用被叫醒，再约在下课那一刻。
        func phase(isStale: Bool) -> ClassPhase {
            if isOver == true || (hasBegun && isStale) { return .over }
            return hasBegun || isStale ? .during : .before
        }
    }

    var alert: ClassAlert
}

/// 0.8.4 用它在下课一分钟后叫醒应用，应用睡着时叫不醒，会留下一个黑条。现在不用了，只留着名字好把那时排下的取消掉。
struct ClassEndAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {}

    var alert: ClassAlert
}
