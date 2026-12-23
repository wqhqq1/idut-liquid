import SwiftUI
import WidgetKit

/// 桌面上的余额。锁屏的那个要在解锁后才显示，单独放在 LockWidgets 里。
struct BalanceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.balance, provider: BalanceTimeline()) { entry in
            BalanceEntryView(entry: entry)
        }
        .configurationDisplayName("玉兰卡余额")
        .description("余额、当天支出和网费，会自己更新。中号还有付款码和用水码按钮。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct BalanceEntryView: View {
    var entry: BalanceEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        BalanceWidgetContent(balance: entry.balance, readAt: entry.readAt, spending: entry.spending, network: entry.network, waterNotice: entry.waterNotice, now: entry.date, family: family)
            .containerBackground(for: .widget) { MagnoliaArt() }
            .widgetURL(AppLink.card.url)
    }
}
