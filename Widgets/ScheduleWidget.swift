import SwiftUI
import WidgetKit

struct ScheduleWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.schedule, provider: Provider()) { entry in
            ScheduleEntryView(entry: entry)
        }
        .configurationDisplayName("课表")
        .description("下一节课、今天和明天的安排。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }

    struct Entry: TimelineEntry {
        var date: Date
        var table: Timetable?
    }

    struct Provider: TimelineProvider {
        func placeholder(in context: Context) -> Entry { Entry(date: .now, table: SampleData.timetable(now: .now)) }

        func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
            let table = SharedStore().load()?.timetable
            completion(Entry(date: .now, table: table ?? (context.isPreview ? SampleData.timetable(now: .now) : nil)))
        }

        func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
            let now = Date.now
            guard let table = SharedStore().load()?.timetable else {
                return completion(Timeline(entries: [Entry(date: now)], policy: .after(now.addingTimeInterval(6 * 3600))))
            }
            let entries = ScheduleMoment.dates(for: table, from: now).map { Entry(date: $0, table: table) }
            completion(Timeline(entries: entries, policy: .atEnd))
        }
    }
}

private struct ScheduleEntryView: View {
    var entry: ScheduleWidget.Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        ScheduleWidgetContent(table: entry.table, now: entry.date, family: family)
            .containerBackground(for: .widget) { Color(uiColor: .secondarySystemGroupedBackground) }
            .widgetURL(AppLink.timetable.url)
    }
}
