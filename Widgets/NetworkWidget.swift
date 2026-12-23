import SwiftUI
import WidgetKit

/// 本月校园网流量和网费。
struct NetworkWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.network, provider: Provider()) { entry in
            NetworkEntryView(entry: entry)
        }
        .configurationDisplayName("校园网")
        .description("这个月还剩多少流量，网费还够用几天。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }

    struct Entry: TimelineEntry {
        var date: Date
        var usage: NetworkUsage?
        var fee: String?

        init(_ snapshot: WidgetSnapshot?, at date: Date = .now) {
            (self.date, usage, fee) = (date, snapshot?.usage, snapshot?.networkBalance)
        }

        static var sample: Entry { Entry(WidgetSnapshot(network: SampleData.network(now: .now), usage: SampleData.usage(now: .now))) }
    }

    struct Provider: TimelineProvider {
        func placeholder(in context: Context) -> Entry { .sample }

        func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
            let entry = Entry(SharedStore().load())
            completion(entry.usage == nil && context.isPreview ? .sample : entry)
        }

        func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
            let isAutomatic = ReloadLog().begin(.network, widget: "\(context.family)", next: WidgetSnapshot.nextRefresh(after: .now))
            Task {
                let snapshot = await NetworkFeed.shared.latest(isAutomatic: isAutomatic)
                completion(Timeline(entries: [Entry(snapshot)], policy: .after(WidgetSnapshot.nextRefresh(after: .now))))
            }
        }
    }
}

private struct NetworkEntryView: View {
    var entry: NetworkWidget.Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        NetworkWidgetContent(usage: entry.usage, fee: entry.fee, now: entry.date, family: family)
            .containerBackground(for: .widget) { Color(uiColor: .secondarySystemGroupedBackground) }
            .widgetURL(AppLink.network.url)
    }
}
