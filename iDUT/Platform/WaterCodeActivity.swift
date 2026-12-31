import ActivityKit
import Foundation
import os

/// 用水码在灵动岛、锁屏和 Apple Watch 上的显示。同一时间只留一个。
@MainActor
enum WaterCodeActivity {
    static var isEnabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    /// 应用自己收掉的。系统要过一会儿才改状态，有时一直不改，不能还当它在岛上。
    private static var closed: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: Preference.closedWaterCodes) ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: Preference.closedWaterCodes) }
    }

    /// 占着几个名额。
    static var count: Int {
        Activity<WaterCodeAttributes>.activities.count { [.active, .pending, .stale].contains($0.activityState) && !closed.contains($0.id) }
    }

    private static var shown: Activity<WaterCodeAttributes>? {
        Activity<WaterCodeAttributes>.activities.first { $0.activityState == .active && !closed.contains($0.id) }
    }

    static var isShowing: Bool { shown != nil }

    /// 岛上那个码什么时候消失。没在岛上时为空。
    static var shownUntil: Date? {
        shown.map { WaterShow.end(expiresAt: AppClock.systemDate(for: $0.content.state.code.expiresAt), since: $0.content.state.since) }
    }

    /// 码在岛上时，隔一会儿叫醒应用看它还在不在。
    static var checks: [Date] {
        guard let shown, let shownUntil else { return [] }
        return WaterShow.checks(since: shown.content.state.since, until: shownUntil)
    }

    /// 放上去、收掉、在锁屏上被划掉，都告诉外面。应用睡着时收不到，醒来再看一次。
    static func watch(_ changed: @escaping @MainActor () -> Void) {
        func follow(_ activity: Activity<WaterCodeAttributes>) {
            Task { for await _ in activity.activityStateUpdates { changed() } }
        }
        Activity<WaterCodeAttributes>.activities.forEach(follow)
        Task { for await activity in Activity<WaterCodeAttributes>.activityUpdates { follow(activity) } }
    }

    static func show(_ code: WaterCode, bath: BathReading?) async throws {
        guard isEnabled else {
            throw SchoolError.unavailable("实时活动未开启，请在系统设置中为 i大工 开启。")
        }
        let running = shown
        let state = WaterCodeAttributes.ContentState(code: code, since: running == nil ? .now : running?.content.state.since, bath: bath)
        let content = ActivityContent(state: state, staleDate: AppClock.systemDate(for: code.expiresAt))
        if let running {
            await running.update(content)
        } else {
            // 系统收掉的可能还留在锁屏上，先清掉，免得出现两个。
            await end()
            do {
                _ = try Activity.request(attributes: WaterCodeAttributes(), content: content, pushType: nil)
            } catch ActivityAuthorizationError.targetMaximumExceeded {
                // 位置被排着的课占满了，用水码要紧，让一个出来。
                await ClassIsland.makeRoom()
                _ = try Activity.request(attributes: WaterCodeAttributes(), content: content, pushType: nil)
            }
        }
    }

    static func updateBath(_ bath: BathReading?) async {
        guard let running = shown else { return }
        var state = running.content.state
        guard state.bath != bath, state.code.isValid(at: AppClock.now) else { return }
        state.bath = bath
        await running.update(ActivityContent(state: state, staleDate: running.content.staleDate))
    }

    static func end() async {
        for activity in Activity<WaterCodeAttributes>.activities { await close(activity) }
    }

    private static func close(_ activity: Activity<WaterCodeAttributes>) async {
        // 系统已经忘掉的不用再记。
        closed = closed.intersection(Activity<WaterCodeAttributes>.activities.map(\.id)).union([activity.id])
        await activity.end(nil, dismissalPolicy: .immediate)
        Logger(subsystem: "local.idut.liquid", category: "water").notice("收掉以后系统说 \("\(activity.activityState)", privacy: .public)")
    }

    /// 码过期后把还挂着的收掉。
    static func removeExpired(at now: Date) async {
        for activity in Activity<WaterCodeAttributes>.activities where !activity.content.state.code.isValid(at: now) { await close(activity) }
    }
}
