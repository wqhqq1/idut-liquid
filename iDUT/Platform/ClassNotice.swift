import Foundation
import UserNotifications

/// 系统不让一次排太多实时活动，应用在后台时也不能往后补。排不下的课到点先发一条普通通知，点开应用就会上岛。
@MainActor
enum ClassNotice {
    static let prefix = "class|"
    /// 系统最多替一个应用存 64 条，给考试提醒留足。
    static let limit = 20

    /// 按最新的课表重排一遍，返回真正排上的。
    static func schedule(_ alerts: [ClassAlert]) async -> [ClassAlert] {
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        guard await ExamAlarm.permission() == .allowed else { return [] }
        let chosen = Array(alerts.prefix(limit))
        for alert in chosen {
            var parts = SchoolCalendar.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: alert.showsAt)
            parts.calendar = SchoolCalendar.calendar
            parts.timeZone = SchoolCalendar.timeZone
            let content = UNMutableNotificationContent()
            content.title = "\(SchoolCalendar.time(alert.start)) \(alert.name)"
            content.body = "\(alert.place)。点开就会放上灵动岛"
            content.sound = .default
            content.threadIdentifier = "class"
            try? await center.add(UNNotificationRequest(
                identifier: prefix + alert.id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            ))
        }
        return chosen
    }
}
