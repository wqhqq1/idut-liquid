import SwiftUI
import WidgetKit

/// 锁屏上的余额。
///
/// “数据保护”权限管的是整个扩展：手机锁着时，扩展里的小组件都只显示占位，解锁后才换成内容。
/// 所以余额单独放一个扩展，课表和用水码按钮不受影响。签名不带这项权限时，改成点一下才显示一会儿。
@main
struct IDUTLockWidgets: WidgetBundle {
    var body: some Widget { LockBalanceWidget() }
}

struct LockBalanceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.lockBalance, provider: BalanceTimeline(hidesNumbers: true)) { entry in
            LockBalanceEntryView(entry: entry)
        }
        .configurationDisplayName("玉兰卡余额")
        .description("余额和当天支出，不会让旁人一眼看到数字。")
        .supportedFamilies([.accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}

private struct LockBalanceEntryView: View {
    var entry: BalanceEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if let cover = entry.cover {
                CoveredBalance(family: family, cover: cover)
            } else {
                BalanceWidgetContent(balance: entry.balance, readAt: entry.readAt, spending: entry.spending, limits: entry.limits, now: entry.date, family: family)
            }
        }
        .containerBackground(for: .widget) { Color.clear }
        .widgetURL(AppLink.card.url)
    }
}
