import ActivityKit
import Foundation

/// 把接下来的课提前排给系统，到点由系统自己放上灵动岛，应用不用开着。
@MainActor
enum ClassIsland {
    private typealias Live = Activity<ClassAttributes>
    private typealias Ending = Activity<ClassEndAttributes>

    /// 系统限制每个应用同时排几个，已经在显示的也算。用水码要用时会让出最晚的一个。
    static let limit = 5

    static var isEnabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    /// 已经排好、还没到时间的，按先后。
    static var waiting: [ClassAlert] {
        Live.activities.filter { $0.activityState == .pending }.map(\.attributes.alert).sorted { $0.showsAt < $1.showsAt }
    }

    /// 照着接下来的课重排一遍：多余的取消，缺的补上，已经排对的不动。返回没排上的。
    static func sync(_ plan: [ClassAlert], closes: Bool, now: Date = .now) async -> [ClassAlert] {
        await ClassIslandKeeper.tidy(at: now)
        var planned = (UserDefaults.standard.dictionary(forKey: Preference.classIslandPlanned) as? [String: Date] ?? [:]).filter { now.timeIntervalSince($0.value) < 2 * 86_400 }
        let shown = Set(Live.activities.filter { $0.activityState != .pending && isKept($0.activityState) }.map(\.attributes.alert.id))
        // 刚下课、还在等那一分钟的，课表里已经没有了，先别动。
        let ending = Set(Ending.activities.filter { $0.activityState == .pending && $0.attributes.alert.end <= now }.map(\.attributes.alert.id))
        let slots = ClassAlert.slots(for: plan.filter { alert in
            if shown.contains(alert.id) { return true }
            // 上过岛又不见了，是用户自己关掉的，不再弹出来。
            if alert.showsAt <= now, let earlier = planned[alert.id], earlier <= now { return false }
            return alert.start > now
        }, limit: limit - WaterCodeActivity.count - 2 * ending.count, closes: closes)

        var placed: Set<String> = [], closing: Set<String> = []
        for activity in Live.activities where isKept(activity.activityState) {
            let alert = activity.attributes.alert
            // 已经上岛的只看课还在不在，没上岛的连时间也要对。
            let isRight = activity.activityState == .pending ? slots.contains(.show(alert)) : plan.contains { $0.id == alert.id }
            if isRight || alert.isTrial || ending.contains(alert.id), placed.insert(alert.id).inserted { continue }
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        for activity in Ending.activities where isKept(activity.activityState) {
            let alert = activity.attributes.alert
            // 换了提前的时间不影响下课，只看是不是同一节。
            let isRight = slots.contains { if case .close(let one) = $0 { one.id == alert.id } else { false } }
            if isRight || alert.isTrial || ending.contains(alert.id), closing.insert(alert.id).inserted { continue }
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        guard isEnabled else { return [] }

        placing: for slot in slots {
            do {
                switch slot {
                case .show(let alert) where !placed.contains(alert.id):
                    try request(alert, now: now, closes: slots.contains(.close(alert)))
                    planned[alert.id] = alert.showsAt
                    placed.insert(alert.id)
                case .close(let alert) where !closing.contains(alert.id):
                    try requestEnd(of: alert)
                    closing.insert(alert.id)
                default: break
                }
            } catch { break placing }
        }
        UserDefaults.standard.set(planned, forKey: Preference.classIslandPlanned)
        // 有没有人来收变了的，下课后留不留字也跟着变。
        for activity in Live.activities where isKept(activity.activityState) {
            let alert = activity.attributes.alert
            guard (activity.content.state.staysAfterEnd ?? false) != closing.contains(alert.id) else { continue }
            var state = activity.content.state
            state.staysAfterEnd = closing.contains(alert.id)
            await activity.update(ActivityContent(state: state, staleDate: alert.end))
        }
        return plan.filter { $0.showsAt > now && !placed.contains($0.id) }
    }

    /// 排不下别的实时活动时，让出最晚的那一个。下次打开应用会补回来。
    static func makeRoom() async {
        let last = Live.activities.filter { $0.activityState == .pending }.max { $0.attributes.alert.showsAt < $1.attributes.alert.showsAt }
        let lastEnd = Ending.activities.filter { $0.activityState == .pending }.max { $0.attributes.alert.closesAt < $1.attributes.alert.closesAt }
        if let lastEnd, last.map({ $0.attributes.alert.showsAt < lastEnd.attributes.alert.closesAt }) ?? true {
            await lastEnd.end(nil, dismissalPolicy: .immediate)
        } else {
            await last?.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// 试一次：几秒后上岛，过一会儿就下课。`startsNow` 是自动截图用的，马上上岛，二十秒后下课。
    static func test(startsNow: Bool = false, closes: Bool = true) async throws {
        for activity in Live.activities where activity.attributes.alert.isTrial { await activity.end(nil, dismissalPolicy: .immediate) }
        for activity in Ending.activities where activity.attributes.alert.isTrial { await activity.end(nil, dismissalPolicy: .immediate) }
        for _ in 0..<2 where Live.activities.count + Ending.activities.count + WaterCodeActivity.count > limit - 2 { await makeRoom() }
        var alert = ClassAlert.trial(at: .now)
        (alert.showsAt, alert.start, alert.end) = (.now, .now + 10, .now + 40)
        let way = UserDefaults.standard.string(forKey: "way") ?? "a"
        try request(alert, now: .now, closes: closes)
        if way != "d" { try requestEnd(of: alert) }
        if way == "c" || way == "d" {
            var next = ClassAlert.trial(at: .now)
            (next.room, next.showsAt, next.start, next.end) = ("下一节", .now + 3600, .now + 4500, .now + 9000)
            try request(next, now: .now, closes: true)
        }
        NSLog("idutprobe 排好了 \(way)，下课 \(alert.end)")
    }

    private static func isKept(_ state: ActivityState) -> Bool { [.active, .pending, .stale].contains(state) }

    private static func request(_ alert: ClassAlert, now: Date, closes: Bool) throws {
        let attributes = ClassAttributes(alert: alert), content = ActivityContent(state: ClassAttributes.ContentState(staysAfterEnd: closes), staleDate: alert.end)
        guard alert.showsAt > now else {
            _ = try Live.request(attributes: attributes, content: content, pushType: nil)
            return
        }
        let notice = AlertConfiguration(
            title: "\(alert.name)", body: "\(SchoolCalendar.time(alert.start)) 上课，\(alert.room ?? "地点未公布")", sound: .default
        )
        _ = try Live.request(attributes: attributes, content: content, pushType: nil, style: .standard, alertConfiguration: notice, start: alert.showsAt)
    }

    /// 定时上岛必须带提醒，给它一段没有声音的，免得下课时响。
    private static func requestEnd(of alert: ClassAlert) throws {
        let notice = AlertConfiguration(title: "下课了", body: "\(alert.name)", sound: .named("silence.wav"))
        _ = try Ending.request(
            attributes: ClassEndAttributes(alert: alert), content: ActivityContent(state: .init(), staleDate: UserDefaults.standard.string(forKey: "way") == "a" ? alert.closesAt + 30 : nil), pushType: nil,
            style: .standard, alertConfiguration: notice, start: alert.closesAt
        )
    }
}
