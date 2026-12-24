import SwiftUI
import WidgetKit

/// 本月校园网流量和网费。
struct NetworkWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetKind.network, intent: NetworkOptions.self, provider: Provider()) { entry in
            NetworkEntryView(entry: entry)
        }
        .configurationDisplayName("校园网")
        .description("本月剩余流量和网费可用天数。长按小组件可设置充值按钮。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }

    struct Entry: TimelineEntry {
        var date: Date
        var usage: NetworkUsage?
        var fee: String?
        var offersRecharge: Bool
        var limits: LowLimits

        init(_ snapshot: WidgetSnapshot?, _ options: NetworkOptions = NetworkOptions(), at date: Date = .now) {
            (self.date, usage, fee) = (date, snapshot?.usage, snapshot?.networkBalance)
            limits = snapshot?.limits ?? LowLimits()
            offersRecharge = NetworkUsage.offersRecharge(fee, always: options.showsRecharge, whenLow: options.showsWhenLow, at: date, within: limits.networkDays)
        }

        static func sample(_ options: NetworkOptions = NetworkOptions()) -> Entry {
            Entry(WidgetSnapshot(network: SampleData.network(now: .now), usage: SampleData.usage(now: .now)), options)
        }
    }

    struct Provider: AppIntentTimelineProvider {
        func placeholder(in context: Context) -> Entry { .sample() }

        func snapshot(for configuration: NetworkOptions, in context: Context) async -> Entry {
            let entry = Entry(SharedStore().load(), configuration)
            return entry.usage == nil && context.isPreview ? .sample(configuration) : entry
        }

        func timeline(for configuration: NetworkOptions, in context: Context) async -> Timeline<Entry> {
            let log = ReloadLog(), saved = SharedStore().load(), isQuick = log.isForWater()
            let next = isQuick ? WidgetSnapshot.nextRefresh(after: .now, readAt: saved?.usage?.readAt) : WidgetSnapshot.nextRefresh(after: .now)
            let isAutomatic = log.begin(.network, widget: "\(context.family)", next: next)
            let snapshot = isQuick ? saved : await NetworkFeed.shared.latest(isAutomatic: isAutomatic)
            return Timeline(entries: [Entry(snapshot, configuration)], policy: .after(isQuick ? next : WidgetSnapshot.nextRefresh(after: .now)))
        }
    }
}

private struct NetworkEntryView: View {
    var entry: NetworkWidget.Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        NetworkWidgetContent(usage: entry.usage, fee: entry.fee, offersRecharge: entry.offersRecharge, limits: entry.limits, now: entry.date, family: family)
            .containerBackground(for: .widget) { Color(uiColor: .secondarySystemGroupedBackground) }
            .widgetURL(AppLink.network.url)
    }
}
