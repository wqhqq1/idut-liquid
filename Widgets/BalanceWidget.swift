import SwiftUI
import WidgetKit

struct BalanceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.balance, provider: Provider()) { entry in
            BalanceEntryView(entry: entry)
        }
        .configurationDisplayName("玉兰卡余额")
        .description("余额和当天支出，大约半小时自动更新一次。中号还有付款码和用水码按钮。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }

    struct Entry: TimelineEntry {
        var date: Date
        var balance: CardBalance?
        var readAt: Date?
        var spending: DaySpending?
        var waterNotice: String?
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
                let snapshot = await BalanceFeed.shared.latest(), now = Date.now
                let changes = [WaterCode.endOfDay(now), snapshot?.waterNotice?.endsAt].compactMap { $0 }.filter { $0 > now }
                let dates = [now] + changes.sorted()
                completion(Timeline(entries: dates.map { entry(snapshot, at: $0) }, policy: .after(now + WidgetSnapshot.refreshInterval)))
            }
        }

        private func entry(_ snapshot: WidgetSnapshot?, at date: Date = .now) -> Entry {
            Entry(
                date: date, balance: snapshot?.balance, readAt: snapshot?.balanceReadAt, spending: snapshot?.spending,
                waterNotice: snapshot?.waterNotice?.text(at: date)
            )
        }
    }
}

private struct BalanceEntryView: View {
    var entry: BalanceWidget.Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        BalanceWidgetContent(balance: entry.balance, readAt: entry.readAt, spending: entry.spending, waterNotice: entry.waterNotice, now: entry.date, family: family)
            .containerBackground(for: .widget) { MagnoliaArt() }
            .widgetURL(AppLink.card.url)
    }
}
