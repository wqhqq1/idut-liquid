import ActivityKit
import Foundation

/// 把接下来的课提前排给系统，到点由系统自己放上灵动岛，应用不用开着。
@MainActor
enum ClassIsland {
    private typealias Live = Activity<ClassAttributes>

    /// 系统限制每个应用同时排几个，已经在显示的也算。留一个给用水码。
    static let limit = 4

    static var isEnabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    /// 已经排好、还没到时间的，按先后。
    static var waiting: [ClassAlert] {
        Live.activities.filter { $0.activityState == .pending }.map(\.attributes.alert).sorted { $0.showsAt < $1.showsAt }
    }

    /// 照着接下来的课重排一遍：多余的取消，缺的补上，已经排对的不动。返回没排上的。
    static func sync(_ plan: [ClassAlert], now: Date = .now) async -> [ClassAlert] {
        await ClassIslandKeeper.tidy(at: now)
        // 已经开始的课不用再排，还挂在岛上的下面会留着。
        let ahead = plan.filter { $0.start > now }.prefix(limit)
        let wanted = Dictionary(ahead.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var placed: Set<String> = []
        for activity in Live.activities where [.active, .pending, .stale].contains(activity.activityState) {
            let alert = activity.attributes.alert
            // 已经上岛的只看课还在不在，没上岛的连时间也要对。
            let isRight = activity.activityState == .pending ? wanted[alert.id] == alert : plan.contains { $0.id == alert.id }
            if isRight || alert.isTrial, !placed.contains(alert.id) {
                placed.insert(alert.id)
            } else {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        guard isEnabled else { return [] }

        var planned = (UserDefaults.standard.dictionary(forKey: Preference.classIslandPlanned) as? [String: Date] ?? [:]).filter { now.timeIntervalSince($0.value) < 2 * 86_400 }
        for alert in ahead where placed.count < limit && !placed.contains(alert.id) {
            // 上过岛又不见了，是用户自己关掉的，不再弹出来。
            if alert.showsAt <= now, let shown = planned[alert.id], shown <= now { continue }
            do { try request(alert, now: now) } catch { break }
            planned[alert.id] = alert.showsAt
            placed.insert(alert.id)
        }
        UserDefaults.standard.set(planned, forKey: Preference.classIslandPlanned)
        return plan.filter { $0.showsAt > now && !placed.contains($0.id) }
    }

    /// 排不下别的实时活动时，让出最晚的那一节。下次打开应用会补回来。
    static func makeRoom() async {
        guard let last = Live.activities.filter({ $0.activityState == .pending }).max(by: { $0.attributes.alert.showsAt < $1.attributes.alert.showsAt }) else { return }
        await last.end(nil, dismissalPolicy: .immediate)
    }

    /// 试一次：几秒后上岛，过一会儿就下课。`startsNow` 是自动截图用的，马上上岛，二十秒后下课。
    static func test(startsNow: Bool = false) async throws {
        for activity in Live.activities where activity.attributes.alert.isTrial { await activity.end(nil, dismissalPolicy: .immediate) }
        if Live.activities.count >= limit { await makeRoom() }
        var alert = ClassAlert.trial(at: .now)
        alert.teachers = UserDefaults.standard.string(forKey: "way")
        if startsNow { (alert.showsAt, alert.start, alert.end) = (.now, .now + 32, .now + 60) }
        try request(alert, now: .now)
    }

    private static func request(_ alert: ClassAlert, now: Date) throws {
        let attributes = ClassAttributes(alert: alert), content = ActivityContent(state: ClassAttributes.ContentState(), staleDate: alert.end)
        guard alert.showsAt > now else {
            let made = try Live.request(attributes: attributes, content: content, pushType: nil)
            NSLog("idutprobe 状态 \(made.activityState) 过期时间 \(String(describing: content.staleDate))")
            Task { for await state in made.activityStateUpdates { NSLog("idutprobe 状态变成 \(state)") } }
            return
        }
        let notice = AlertConfiguration(
            title: "\(alert.name)", body: "\(SchoolCalendar.time(alert.start)) 上课，\(alert.room ?? "地点未公布")", sound: .default
        )
        _ = try Live.request(attributes: attributes, content: content, pushType: nil, style: .standard, alertConfiguration: notice, start: alert.showsAt)
    }
}
