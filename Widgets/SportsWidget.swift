import SwiftUI
import WidgetKit

/// 本学期的体育打卡次数。
struct SportsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.sports, provider: Provider()) { entry in
            SportsEntryView(entry: entry)
        }
        .configurationDisplayName("体育打卡")
        .description("这学期打了几次卡，还差几次。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }

    struct Entry: TimelineEntry {
        var date: Date
        var count: SportsCount?
    }

    struct Provider: TimelineProvider {
        func placeholder(in context: Context) -> Entry { Entry(date: .now, count: SampleData.sports(now: .now)) }

        func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
            completion(Entry(date: .now, count: SharedStore().load()?.sports ?? (context.isPreview ? SampleData.sports(now: .now) : nil)))
        }

        func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
            let isAutomatic = ReloadLog().begin(.sports, widget: "\(context.family)", next: WidgetSnapshot.nextRefresh(after: .now))
            Task {
                let count = await SportsFeed.shared.latest(isAutomatic: isAutomatic)
                completion(Timeline(entries: [Entry(date: .now, count: count)], policy: .after(WidgetSnapshot.nextRefresh(after: .now))))
            }
        }
    }
}

private struct SportsEntryView: View {
    var entry: SportsWidget.Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        SportsWidgetContent(count: entry.count, now: entry.date, family: family)
            .containerBackground(for: .widget) { Color(uiColor: .secondarySystemGroupedBackground) }
            .widgetURL(AppLink.sports.url)
    }
}
