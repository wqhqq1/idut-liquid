import ActivityKit
import Foundation

/// 上课了改成倒数下课，下课了收掉。应用每次被系统叫醒时都顺手看一眼。
/// 只有应用的进程看得到实时活动，小组件里拿到的总是空的。
enum ClassIslandKeeper {
    static func states() -> String {
        (Activity<ClassAttributes>.activities.map { "课:\($0.activityState)" } + Activity<ClassEndAttributes>.activities.map { "收:\($0.activityState)" }).joined(separator: ",")
    }

    static func tidy(at now: Date = .now) async {
        let end = Activity<ClassAttributes>.activities.map { now.timeIntervalSince($0.attributes.alert.end) }.max() ?? 0
        NSLog("idutprobe 收拾前 \(states()) 离下课 \(Int(end)) 秒")
        defer { NSLog("idutprobe 收拾后 \(states())") }
        let promised = Set(Activity<ClassEndAttributes>.activities.filter { $0.activityState == .pending && $0.attributes.alert.closesAt > now + 2 }.map(\.attributes.alert.id))
        for activity in Activity<ClassAttributes>.activities {
            let alert = activity.attributes.alert
            guard [.active, .stale].contains(activity.activityState) else { continue }
            // 约好了来收的等它，没约的一下课就收。叫醒应用的那一下可能早到一点点。
            if alert.end <= now + 2 {
                if !promised.contains(alert.id) { await activity.end(nil, dismissalPolicy: .immediate) }
            } else if alert.start <= now, !activity.content.state.hasBegun {
                var state = activity.content.state
                state.hasBegun = true
                await activity.update(ActivityContent(state: state, staleDate: alert.end))
            }
        }
        for activity in Activity<ClassEndAttributes>.activities where [.active, .stale].contains(activity.activityState) || activity.attributes.alert.closesAt <= now + 2 {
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
            for await state in activity.activityStateUpdates { NSLog("idutprobe \(Attributes.self) 变成 \(state)"); if state == .active || state == .stale { await tidy() } }
            watched?.remove(activity.id)
        }
    }
}
