import SwiftUI
import WidgetKit

/// 锁屏上的用水码，点一下就读取或申请，然后上岛。
struct WaterCodeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.water, provider: Provider()) { entry in
            WaterCodeEntryView(entry: entry)
        }
        .configurationDisplayName("洗浴用水码")
        .description("点一下，今天的用水码就会出现在灵动岛和锁屏上。")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular])
    }

    struct Entry: TimelineEntry {
        var date: Date
        var status: WaterCodeStatus
    }

    struct Provider: TimelineProvider {
        func placeholder(in context: Context) -> Entry { Entry(date: .now, status: .available) }

        func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
            completion(context.isPreview ? placeholder(in: context) : Entry(date: .now, status: WaterCodeStatus(SharedStore().load(), at: .now)))
        }

        func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
            let snapshot = SharedStore().load(), now = Date.now
            let dates = [now] + WaterCodeStatus.changes(snapshot, after: now)
            completion(Timeline(entries: dates.map { Entry(date: $0, status: WaterCodeStatus(snapshot, at: $0)) }, policy: .atEnd))
        }
    }
}

private struct WaterCodeEntryView: View {
    var entry: WaterCodeWidget.Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        WaterCodeWidgetContent(status: entry.status, family: family)
            .containerBackground(for: .widget) { Color.clear }
            .widgetURL(AppLink.waterCode.url)
    }
}
