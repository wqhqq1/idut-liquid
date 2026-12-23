import SwiftUI
import WidgetKit

/// 桌面上的余额。锁屏的那个要在解锁后才显示，单独放在 LockWidgets 里。
struct BalanceWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetKind.balance, intent: BalanceOptions.self, provider: BalanceOptionsTimeline()) { entry in
            BalanceEntryView(entry: entry)
        }
        .configurationDisplayName("玉兰卡余额")
        .description("余额、当天支出、网费和电费，会自己更新。加上以后长按它，点“编辑小组件”，可以选按钮。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct BalanceEntryView: View {
    var entry: BalanceEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        BalanceWidgetContent(balance: entry.balance, readAt: entry.readAt, spending: entry.spending, network: entry.network, electricity: entry.electricity, limits: entry.limits, waterNotice: entry.waterNotice, showsWater: entry.showsWater, buttons: entry.buttons, showsRecharge: entry.showsRecharge, now: entry.date, family: family)
            .containerBackground(for: .widget) { MagnoliaArt() }
            .widgetURL(AppLink.card.url)
    }
}
