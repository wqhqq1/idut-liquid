import Foundation
import UserNotifications

/// 余额不足和玉兰卡消费的本机通知。应用和小组件共用。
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

    /// 应用负责切换账号和开关，小组件只能在已有记录的账号下检查消费。
    static func configureSpending(account: String?) {
        let old = SpendingNoticeLog().configure(account: account)
        guard !old.isEmpty else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: old)
        center.removeDeliveredNotifications(withIdentifiers: old)
    }

    /// 不依赖余额是否低于阈值。每笔单独送达，即使余额同时有充值也能发现消费。
    func checkSpending(_ log: TradeLog, account: String) async {
        let center = UNUserNotificationCenter.current(), ledger = SpendingNoticeLog()
        let notices = ledger.claim(log, account: account, allowed: await Self.isAllowed(center))
        for notice in notices {
            guard ledger.contains(notice.id) else { continue }
            let content = UNMutableNotificationContent()
            content.title = notice.title
            content.body = notice.body
            content.threadIdentifier = "card-spending"
            if LowNotice.postpones(at: .now) == nil { content.sound = .default }
            else { content.interruptionLevel = .passive }
            do {
                try await center.add(UNNotificationRequest(identifier: notice.id, content: content, trigger: nil))
                // 系统接收通知期间用户可能已退出或关闭了消费提醒。
                if !ledger.contains(notice.id) {
                    center.removePendingNotificationRequests(withIdentifiers: [notice.id])
                    center.removeDeliveredNotifications(withIdentifiers: [notice.id])
                }
            } catch {
                ledger.release(notice.id)
            }
        }
    }

    /// 退出登录，或者关掉了余额不足提醒。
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
