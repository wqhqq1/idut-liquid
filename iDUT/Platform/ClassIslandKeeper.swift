import ActivityKit
import Foundation

/// 上课了改成倒数下课，下课一分钟后收掉。应用每次被系统叫醒时都顺手看一眼。
/// 只有应用的进程看得到实时活动，小组件里拿到的总是空的。
enum ClassIslandKeeper {
    private static func isShown(_ state: ActivityState) -> Bool { [.active, .stale].contains(state) }

    static func tidy(at now: Date = .now) async {
        func states() -> String { Activity<ClassAttributes>.activities.map { "课:\($0.activityState) 上课\($0.content.state.hasBegun) 下课\($0.content.state.isOver ?? false) 过期\($0.content.staleDate.map { Int($0.timeIntervalSince(now)) } ?? -1)" }.joined(separator: ",") }
        let end = Activity<ClassAttributes>.activities.map { now.timeIntervalSince($0.attributes.alert.end) }.max() ?? 0
        NSLog("idutprobe 收拾前 \(states()) 离下课 \(Int(end)) 秒")
        defer { NSLog("idutprobe 收拾后 \(states())") }
        for activity in Activity<ClassAttributes>.activities where isShown(activity.activityState) {
            let alert = activity.attributes.alert
            // 叫醒应用的那一下可能早到一点点。
            if alert.closesAt <= now + 2 {
                await activity.end(nil, dismissalPolicy: .immediate)
            } else if alert.end <= now + 2 {
                if activity.content.state.isOver != true { await activity.update(ActivityContent(state: .init(hasBegun: true, isOver: true), staleDate: nil)) }
            } else if alert.start <= now + 2, !activity.content.state.hasBegun {
                await activity.update(ActivityContent(state: .init(hasBegun: true), staleDate: alert.end))
            }
        }
        // 旧版本排下的。
        for activity in Activity<ClassEndAttributes>.activities { await activity.end(nil, dismissalPolicy: .immediate) }
    }

    /// 用户点了关闭。还没到时间的不动，下一节照常上岛。
    static func closeShown() async {
        for activity in Activity<ClassAttributes>.activities where isShown(activity.activityState) {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// 应用里的“全部收掉”：正在显示的都结束，用水码也算，还没到时间的课照旧。返回收了几个。
    static func closeEverything() async -> Int {
        var count = 0
        func close<Attributes: ActivityAttributes>(_ activities: [Activity<Attributes>]) async {
            for activity in activities where activity.activityState != .pending {
                if isShown(activity.activityState) { count += 1 }
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        await close(Activity<ClassAttributes>.activities)
        await close(Activity<ClassEndAttributes>.activities)
        await close(Activity<WaterCodeAttributes>.activities)
        return count
    }

    /// 应用醒着的时候，上岛和下课都马上知道。
    @MainActor
    static func watch() {
        guard watched == nil else { return }
        watched = []
        Task { for await activity in Activity<ClassAttributes>.activityUpdates { follow(activity) } }
        for activity in Activity<ClassAttributes>.activities { follow(activity) }
    }

    @MainActor private static var watched: Set<String>?

    @MainActor
    private static func follow(_ activity: Activity<ClassAttributes>) {
        guard watched?.insert(activity.id).inserted == true else { return }
        Task {
            for await state in activity.activityStateUpdates where isShown(state) {
                NSLog("idutprobe 变成 \(state)")
                await tidy()
                let alert = activity.attributes.alert
                guard state == .stale, alert.end <= .now else { continue }
                try? await Task.sleep(for: .seconds(max(0, alert.closesAt.timeIntervalSinceNow)))
                await tidy()
            }
            watched?.remove(activity.id)
        }
    }
}
