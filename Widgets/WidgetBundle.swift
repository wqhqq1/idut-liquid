import SwiftUI
import UserNotifications
import WidgetKit

@main
struct IDUTWidgets: WidgetBundle {
    init() {
        Task {
            let center = UNUserNotificationCenter.current()
            for round in 0..<12 {
                let status = await center.notificationSettings().authorizationStatus.rawValue
                let content = UNMutableNotificationContent()
                (content.title, content.body) = ("小组件发的 \(round)", "试一下")
                do {
                    try await center.add(UNNotificationRequest(identifier: "widget-\(round)", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)))
                    NSLog("idutprobe 小组件 权限\(status) 发了 \(round)")
                } catch { NSLog("idutprobe 小组件 权限\(status) 没发成 \(error)") }
                let ids = await center.deliveredNotifications().map(\.request.identifier).sorted()
                NSLog("idutprobe 小组件看到已送达 \(ids)")
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    var body: some Widget {
        ScheduleWidget()
        BalanceWidget()
        SportsWidget()
        NetworkWidget()
        WaterCodeWidget()
        ClassLiveActivity()
        WaterCodeLiveActivity()
        WaterCodeControl()
    }
}
