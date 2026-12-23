import ActivityKit
import Foundation
import os

/// 只在试验分支里用：看系统什么时候叫醒谁，小组件进程能不能更新和收掉实时活动。
enum IslandProbe {
    static let log = Logger(subsystem: "idut.probe", category: "island")
    static func say(_ text: String) { log.notice("\(ProcessInfo.processInfo.processName, privacy: .public) \(text, privacy: .public)") }

    static func states() -> String { Activity<ClassAttributes>.activities.map { "\($0.id.prefix(4)):\($0.activityState)" }.joined(separator: ",") }

    static func request(_ alert: ClassAlert, stale: Date) throws {
        _ = try Activity.request(
            attributes: ClassAttributes(alert: alert), content: ActivityContent(state: .init(), staleDate: stale), pushType: nil, style: .standard,
            alertConfiguration: AlertConfiguration(title: "快上课了", body: "\(alert.name)", sound: .default), start: alert.showsAt
        )
    }

    static func run() async {
        for old in Activity<ClassAttributes>.activities { await old.end(nil, dismissalPolicy: .immediate) }
        var count = 0
        for index in 1...30 {
            let start = Date.now + Double(index) * 3600
            do {
                try request(ClassAlert(name: "试\(index)", start: start, end: start + 600, showsAt: start - 300), stale: start + 600)
                count += 1
            } catch {
                say("排到第 \(index) 个时失败：\(error)")
                break
            }
        }
        say("一次排了 \(count) 个：\(states())")
        for old in Activity<ClassAttributes>.activities { await old.end(nil, dismissalPolicy: .immediate) }
        say("清掉以后：\(states())")
        let now = Date.now
        let alert = ClassAlert(name: "大学物理", room: "综一 203", start: now + 90, end: now + 180, showsAt: now + 45)
        do { try request(alert, stale: alert.end); say("排好了，\(alert.showsAt) 上岛，\(alert.end) 下课：\(states())") } catch { say("没排上：\(error)") }
    }

    static func seen(_ place: String, _ alert: ClassAlert, _ state: ClassAttributes.ContentState, isStale: Bool) {
        say("画\(place) stale=\(isStale) begun=\(state.hasBegun) 看得到：\(states())")
        if isStale {
            Task {
                for item in Activity<ClassAttributes>.activities { await item.end(nil, dismissalPolicy: .immediate); say("试着收掉 \(item.id.prefix(4))，现在 \(item.activityState)") }
            }
        } else if !state.hasBegun, Date.now >= alert.start {
            Task {
                for item in Activity<ClassAttributes>.activities {
                    await item.update(ActivityContent(state: .init(hasBegun: true), staleDate: alert.end)); say("试着更新 \(item.id.prefix(4))，现在 \(item.content.state.hasBegun)")
                }
            }
        }
    }
}
