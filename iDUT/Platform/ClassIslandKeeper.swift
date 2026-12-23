import ActivityKit
import Foundation

/// 上课了改成倒数下课，下课了收掉。应用每次被系统叫醒时都顺手看一眼。
/// 只有应用的进程看得到实时活动，小组件里拿到的总是空的。
enum ClassIslandKeeper {
    static func tidy(at now: Date = .now) async {
        for activity in Activity<ClassAttributes>.activities {
            let alert = activity.attributes.alert
            guard [.active, .stale].contains(activity.activityState) else { continue }
            // 叫醒应用的那一下可能早到一点点。
            if alert.end <= now + 2 {
                await activity.end(nil, dismissalPolicy: .immediate)
            } else if alert.start <= now, !activity.content.state.hasBegun {
                await activity.update(ActivityContent(state: .init(hasBegun: true), staleDate: alert.end))
            }
        }
        for activity in Activity<ClassEndAttributes>.activities where [.active, .stale].contains(activity.activityState) {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// 用户点了关闭。还没到时间的不动，下一节照常上岛。
    static func closeShown() async {
        var closed: Set<String> = []
        for activity in Activity<ClassAttributes>.activities where [.active, .stale].contains(activity.activityState) {
            closed.insert(activity.attributes.alert.id)
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        for activity in Activity<ClassEndAttributes>.activities where closed.contains(activity.attributes.alert.id) {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// 应用还留在后台时不会重新启动，要靠状态变化知道该收拾了。
    @MainActor
    static func watch() {
        guard watched == nil else { return }
        watched = []
        Task { for await activity in Activity<ClassEndAttributes>.activityUpdates { follow(activity) } }
        Task { for await activity in Activity<ClassAttributes>.activityUpdates { follow(activity) } }
        for activity in Activity<ClassEndAttributes>.activities { follow(activity) }
        for activity in Activity<ClassAttributes>.activities { follow(activity) }
    }

    @MainActor private static var watched: Set<String>?

    @MainActor
    private static func follow<Attributes: ActivityAttributes>(_ activity: Activity<Attributes>) {
        guard watched?.insert(activity.id).inserted == true else { return }
        Task {
            for await state in activity.activityStateUpdates where state == .active || state == .stale { await tidy() }
            watched?.remove(activity.id)
        }
    }
}
