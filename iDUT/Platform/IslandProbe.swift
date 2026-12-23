import ActivityKit
import Foundation
import os

/// 只在试验分支里用：应用被系统叫醒时能不能收掉旧的、排上新的。
enum IslandProbe {
    static let log = Logger(subsystem: "idut.probe", category: "island")
    static func say(_ text: String) { log.notice("\(text, privacy: .public)") }
    static func states() -> String { Activity<ClassAttributes>.activities.map { "\($0.attributes.alert.name):\($0.activityState)" }.joined(separator: ",") }

    @MainActor static func run(isSetUp: Bool) async {
        say("应用启动，看得到：\(states())")
        await ClassIslandKeeper.tidy()
        say("收拾以后：\(states())")
        let now = Date.now
        let plan = isSetUp
            ? [ClassAlert(name: "甲", room: "A1", start: now + 10, end: now + 20, showsAt: now), ClassAlert(name: "乙", room: "B2", start: now + 60, end: now + 90, showsAt: now + 40)]
            : [ClassAlert(name: "丙", room: "C3", start: now + 60, end: now + 90, showsAt: now + 30)]
        for alert in plan {
            do {
                let content = ActivityContent(state: ClassAttributes.ContentState(), staleDate: alert.end)
                if alert.showsAt <= now { _ = try Activity.request(attributes: ClassAttributes(alert: alert), content: content, pushType: nil) } else {
                    _ = try Activity.request(attributes: ClassAttributes(alert: alert), content: content, pushType: nil, style: .standard,
                                             alertConfiguration: AlertConfiguration(title: "\(alert.name)", body: "上课", sound: .default), start: alert.showsAt)
                }
                say("排上了 \(alert.name)")
            } catch { say("没排上 \(alert.name)：\(error)") }
        }
        say("现在：\(states())")
    }
}
