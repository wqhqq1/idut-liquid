import ActivityKit
import Foundation

/// 把接下来的课提前排给系统，到点由系统自己放上灵动岛，应用不用开着。
@MainActor
enum ClassIsland {
    private typealias Live = Activity<ClassAttributes>

    /// 系统限制每个应用同时排几个，已经在显示的也算。用水码要用时会让出最晚的一个。
    static let limit = 5

    static var isEnabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    /// 已经排好、还没到时间的，按先后。
    static var waiting: [ClassAlert] {
        Live.activities.filter { $0.activityState == .pending }.map(\.attributes.alert).sorted { $0.showsAt < $1.showsAt }
    }

    /// 照着接下来的课重排一遍：多余的取消，缺的补上，已经排对的不动。返回没排上的。
    static func sync(_ plan: [ClassAlert], now: Date = .now) async -> [ClassAlert] {
        await ClassIslandKeeper.tidy(at: now)
        var planned = (UserDefaults.standard.dictionary(forKey: Preference.classIslandPlanned) as? [String: Date] ?? [:]).filter { now.timeIntervalSince($0.value) < 2 * 86_400 }
        let shown = Set(Live.activities.filter { $0.activityState != .pending && isKept($0.activityState) }.map(\.attributes.alert.id))
        // 刚下课、还写着“下课了”的，课表里已经没有了，等到点再收。
        let ending = Set(Live.activities.filter { isKept($0.activityState) && $0.attributes.alert.end <= now }.map(\.attributes.alert.id))
        let wanted = plan.filter { alert in
            if shown.contains(alert.id) { return true }
            // 上过岛又不见了，是用户自己关掉的，不再弹出来。
            if alert.showsAt <= now, let earlier = planned[alert.id], earlier <= now { return false }
            return alert.start > now
        }.prefix(max(limit - WaterCodeActivity.count - ending.count, 0))
        var placed: Set<String> = []
        for activity in Live.activities where isKept(activity.activityState) {
            let alert = activity.attributes.alert
            // 已经上岛的只看课还在不在，没上岛的连时间也要对。
            // 0.8.5 把过期的时间约在了下课，换成约在上课。
            let isOld = activity.content.staleDate.map { $0 >= alert.end } ?? false
            let isRight = activity.activityState == .pending ? wanted.contains(alert) && (!isOld || alert.beginsAtOnce) : plan.contains { $0.id == alert.id }
            if isRight || alert.isTrial || ending.contains(alert.id), placed.insert(alert.id).inserted { continue }
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        guard isEnabled else { return [] }
        for alert in wanted where !placed.contains(alert.id) {
            do { try request(alert, now: now) } catch { break }
            planned[alert.id] = alert.showsAt
            placed.insert(alert.id)
        }
        UserDefaults.standard.set(planned, forKey: Preference.classIslandPlanned)
        await keepWakeCalls()
        return plan.filter { $0.showsAt > now && !placed.contains($0.id) }
    }

    /// 排不下别的实时活动时，让出最晚的那一个。下次打开应用会补回来。
    static func makeRoom() async {
        await Live.activities.filter { $0.activityState == .pending }.max { $0.attributes.alert.showsAt < $1.attributes.alert.showsAt }?
            .end(nil, dismissalPolicy: .immediate)
    }

    /// 试一次：几秒后上岛，过一会儿就下课。`startsNow` 是自动截图用的，马上上岛。
    static func test(startsNow: Bool = false) async throws {
        for activity in Live.activities where activity.attributes.alert.isTrial { await activity.end(nil, dismissalPolicy: .immediate) }
        if Live.activities.count + WaterCodeActivity.count >= limit { await makeRoom() }
        var alert = ClassAlert.trial(at: .now)
        if startsNow { alert.showsAt = .now }
        if let more = UserDefaults.standard.string(forKey: Preference.startClassName) { alert.name += more }
        try request(alert, now: .now)
        await keepWakeCalls()
    }

    /// 每节课下课后都要叫醒一次应用，已经在显示的也算。用水码在岛上时也要。
    static func keepWakeCalls() async {
        await WakeCall.shared.set(Live.activities.filter { isKept($0.activityState) }.flatMap(\.attributes.alert.wakesAt) + WaterCodeActivity.checks)
    }

    private static func isKept(_ state: ActivityState) -> Bool { [.active, .pending, .stale].contains(state) }

    private static func request(_ alert: ClassAlert, now: Date) throws {
        let state = ClassAttributes.ContentState(hasBegun: alert.beginsAtOnce)
        let attributes = ClassAttributes(alert: alert), content = ActivityContent(state: state, staleDate: alert.beginsAtOnce ? alert.end : alert.start)
        guard alert.showsAt > now else {
            _ = try Live.request(attributes: attributes, content: content, pushType: nil)
            return
        }
        let notice = AlertConfiguration(
            title: "\(alert.name)", body: "\(SchoolCalendar.time(alert.start)) 上课，\(alert.room ?? "地点未公布")", sound: .default
        )
        _ = try Live.request(attributes: attributes, content: content, pushType: nil, style: .standard, alertConfiguration: notice, start: alert.showsAt)
    }
}
