import SwiftUI
import WidgetKit

struct BalanceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.balance, provider: Provider()) { entry in
            BalanceEntryView(entry: entry)
        }
        .configurationDisplayName("玉兰卡余额")
        .description("余额和当天支出，大约半小时自动更新一次。中号还能直接打开付款码和用水码。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }

    struct Entry: TimelineEntry {
        var date: Date
        var balance: CardBalance?
        var readAt: Date?
        var spending: DaySpending?
    }

    struct Provider: TimelineProvider {
        func placeholder(in context: Context) -> Entry { 
            Entry(date: .now, balance: SampleData.balance, readAt: .now, spending: SampleData.spending(now: .now))
        }

        func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
            let entry = entry(SharedStore().load())
            completion(entry.balance == nil && context.isPreview ? placeholder(in: context) : entry)
        }

        /// 半小时后请系统再来要一次。零点也换一次，昨天的支出不能留到今天。
        func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
            Task {
                let entry = entry(await BalanceFeed.shared.latest())
                var tomorrow = entry
                tomorrow.date = WaterCode.endOfDay(entry.date)
                completion(Timeline(entries: [entry, tomorrow], policy: .after(.now + WidgetSnapshot.refreshInterval)))
            }
        }

        private func entry(_ snapshot: WidgetSnapshot?) -> Entry {
            Entry(date: .now, balance: snapshot?.balance, readAt: snapshot?.balanceReadAt, spending: snapshot?.spending)
        }
    }
}

private struct BalanceEntryView: View {
    var entry: BalanceWidget.Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        BalanceWidgetContent(balance: entry.balance, readAt: entry.readAt, spending: entry.spending, now: entry.date, family: family)
            .containerBackground(for: .widget) { MagnoliaArt() }
            .widgetURL(AppLink.card.url)
    }
}
