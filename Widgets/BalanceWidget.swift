import SwiftUI
import WidgetKit

struct BalanceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.balance, provider: Provider()) { entry in
            BalanceEntryView(entry: entry)
        }
        .configurationDisplayName("玉兰卡余额")
        .description("看余额，点右上角刷新。中号还能直接打开付款码和用水码。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }

    struct Entry: TimelineEntry {
        var date: Date
        var balance: CardBalance?
        var readAt: Date?
    }

    struct Provider: TimelineProvider {
        func placeholder(in context: Context) -> Entry { Entry(date: .now, balance: SampleData.balance, readAt: .now) }

        func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
            let entry = current()
            completion(entry.balance == nil && context.isPreview ? placeholder(in: context) : entry)
        }

        /// 余额由应用读取后写进共享存储，这里只负责显示，隔天再刷一次好让日期准确。
        func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
            completion(Timeline(entries: [current()], policy: .after(WaterCode.endOfDay(.now))))
        }

        private func current() -> Entry {
            let snapshot = SharedStore().load()
            return Entry(date: .now, balance: snapshot?.balance, readAt: snapshot?.balanceReadAt)
        }
    }
}

private struct BalanceEntryView: View {
    var entry: BalanceWidget.Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        BalanceWidgetContent(balance: entry.balance, readAt: entry.readAt, now: entry.date, family: family)
            .containerBackground(for: .widget) { MagnoliaArt() }
            .widgetURL(AppLink.card.url)
    }
}
