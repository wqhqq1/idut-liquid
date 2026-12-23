import Foundation
import UserNotifications

/// 余额不足时发一条本机通知。应用和小组件读到新数字以后都会来看一眼，谁先看到谁发。
actor LowAlarm {
    static let shared = LowAlarm()
    static let prefix = "low|"

    /// 这一次不足已经提醒过的。放在共用的地方，应用和小组件不会各发一遍。
    private let file = SharedStore.container?.appendingPathComponent("local.idut.low.json")

    func check(now: Date = .now) async {
        guard let file, let snapshot = SharedStore().load(), !snapshot.isDemo, snapshot.notifiesLow != false else { return }
        let told = (try? JSONDecoder().decode(Set<Bill>.self, from: Data(contentsOf: file))) ?? []
        let (send, recovered) = LowNotice.review(snapshot, told: told, use: PowerUse(PowerLog().load(), now: now), now: now)
        var after = told.subtracting(recovered)
        let center = UNUserNotificationCenter.current()
        let gone = told.intersection(recovered).map { Self.prefix + $0.rawValue }
        if !gone.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: gone)
            center.removeDeliveredNotifications(withIdentifiers: gone)
        }
        if !send.isEmpty, await Self.isAllowed(center) {
            for notice in send {
                let content = UNMutableNotificationContent()
                (content.title, content.body, content.sound) = (notice.title, notice.body, .default)
                content.threadIdentifier = "low"
                let wait = LowNotice.postpones(at: now).map { $0.timeIntervalSince(now) } ?? 1
                let request = UNNotificationRequest(
                    identifier: Self.prefix + notice.bill.rawValue, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(wait, 1), repeats: false)
                )
                if (try? await center.add(request)) != nil { after.insert(notice.bill) }
            }
        }
        if after != told, let data = try? JSONEncoder().encode(after) { try? data.write(to: file, options: SharedStore.writing) }
    }

    /// 退出登录，或者关掉了提醒。
    func clear() {
        let all = Bill.allCases.map { Self.prefix + $0.rawValue }, center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: all)
        center.removeDeliveredNotifications(withIdentifiers: all)
        if let file { try? FileManager.default.removeItem(at: file) }
    }

    private static func isAllowed(_ center: UNUserNotificationCenter) async -> Bool {
        [.authorized, .provisional, .ephemeral].contains(await center.notificationSettings().authorizationStatus)
    }
}
