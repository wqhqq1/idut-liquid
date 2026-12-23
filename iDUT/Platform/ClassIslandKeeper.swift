import ActivityKit
import Foundation

/// 上课了改成倒数下课，下课了收掉。应用每次被系统叫醒时都顺手看一眼。
/// 只有应用的进程看得到实时活动，小组件里拿到的总是空的。
enum ClassIslandKeeper {
    static func tidy(at now: Date = .now) async {
        for activity in Activity<ClassAttributes>.activities {
            let alert = activity.attributes.alert
            guard [.active, .stale].contains(activity.activityState) else { continue }
            if alert.end <= now {
                await activity.end(nil, dismissalPolicy: .immediate)
            } else if alert.start <= now, !activity.content.state.hasBegun {
                await activity.update(ActivityContent(state: .init(hasBegun: true), staleDate: alert.end))
            }
        }
    }

    /// 用户点了关闭。还没到时间的不动，下一节照常上岛。
    static func closeShown() async {
        for activity in Activity<ClassAttributes>.activities where [.active, .stale].contains(activity.activityState) {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
