import ActivityKit
import Foundation

/// 用水码在灵动岛、锁屏和 Apple Watch 上的显示。同一时间只留一个。
@MainActor
enum WaterCodeActivity {
    static var isEnabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    /// 占着几个名额。
    static var count: Int { Activity<WaterCodeAttributes>.activities.count { [.active, .pending, .stale].contains($0.activityState) } }

    static var isShowing: Bool { shownUntil != nil }

    /// 岛上那个码什么时候失效。没在岛上时为空。
    static var shownUntil: Date? {
        Activity<WaterCodeAttributes>.activities.first { $0.activityState == .active }.map { AppClock.systemDate(for: $0.content.state.code.expiresAt) }
    }

    /// 放上去、收掉、在锁屏上被划掉，都告诉外面。应用睡着时收不到，醒来再看一次。
    static func watch(_ changed: @escaping @MainActor () -> Void) {
        func follow(_ activity: Activity<WaterCodeAttributes>) {
            Task { for await _ in activity.activityStateUpdates { changed() } }
        }
        Activity<WaterCodeAttributes>.activities.forEach(follow)
        Task { for await activity in Activity<WaterCodeAttributes>.activityUpdates { follow(activity) } }
    }

    static func show(_ code: WaterCode) async throws {
        guard isEnabled else {
            throw SchoolError.unavailable("实时活动没有打开。可以在系统“设置”的 i大工 里打开，再试一次。")
        }
        let content = ActivityContent(state: WaterCodeAttributes.ContentState(code: code), staleDate: AppClock.systemDate(for: code.expiresAt))
        if let running = Activity<WaterCodeAttributes>.activities.first(where: { $0.activityState == .active }) {
            await running.update(content)
        } else {
            do {
                _ = try Activity.request(attributes: WaterCodeAttributes(), content: content, pushType: nil)
            } catch ActivityAuthorizationError.targetMaximumExceeded {
                // 位置被排着的课占满了，用水码要紧，让一个出来。
                await ClassIsland.makeRoom()
                _ = try Activity.request(attributes: WaterCodeAttributes(), content: content, pushType: nil)
            }
        }
    }

    static func end() async {
        for activity in Activity<WaterCodeAttributes>.activities { await activity.end(nil, dismissalPolicy: .immediate) }
    }

    /// 码过期后把还挂着的收掉。
    static func removeExpired(at now: Date) async {
        for activity in Activity<WaterCodeAttributes>.activities where !activity.content.state.code.isValid(at: now) {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
