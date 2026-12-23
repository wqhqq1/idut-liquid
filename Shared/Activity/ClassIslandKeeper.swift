import ActivityKit
import Foundation

/// 上课了改成倒数下课，下课了收掉。应用和小组件被系统叫醒时都顺手看一眼。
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
}
