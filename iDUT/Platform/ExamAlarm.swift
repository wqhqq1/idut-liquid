import Foundation
import UserNotifications

/// 考试提醒。全部是本机排好的定时通知，不经过任何服务器，应用没开也会准时响。
@MainActor
enum ExamAlarm {
    enum Permission { case unknown, allowed, denied }

    static let prefix = "exam|"
    private static var center: UNUserNotificationCenter { .current() }

    static func permission() async -> Permission {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: .unknown
        case .denied: .denied
        default: .allowed
        }
    }

    /// 第一次会弹出系统的询问。
    static func ask() async -> Permission {
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        return await permission()
    }

    /// 按最新的考试安排重新排一遍，时间改了、考试取消了都不会留下旧的。
    static func schedule(_ alerts: [ExamReminder.Alert]) async {
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        for alert in alerts {
            var parts = SchoolCalendar.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: alert.at)
            // 写明时区，手机带到别的时区也按学校的时间响。
            parts.calendar = SchoolCalendar.calendar
            parts.timeZone = SchoolCalendar.timeZone
            try? await center.add(UNNotificationRequest(
                identifier: prefix + alert.id, content: content(alert.title, alert.body),
                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            ))
        }
    }

    /// 五秒后响一次，用来确认手机上收得到。
    static func test(_ alert: ExamReminder.Alert) async {
        try? await center.add(UNNotificationRequest(
            identifier: "test", content: content(alert.title, alert.body), trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        ))
    }

    private static func content(_ title: String, _ body: String) -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.threadIdentifier = "exam"
        return content
    }
}
