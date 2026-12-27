import SwiftUI
import WidgetKit

/// 本月校园网流量和网费。
struct NetworkWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetKind.network, intent: NetworkOptions.self, provider: Provider()) { entry in
            NetworkEntryView(entry: entry)
        }
        .configurationDisplayName("校园网")
        .description("本月剩余流量和网费可用天数，大号还显示近两周用量。长按小组件可设置充值按钮。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }

    struct Entry: TimelineEntry {
        var date: Date
        var usage: NetworkUsage?
        var readings: [TrafficReading] = []
        var fee: String?
        var offersRecharge: Bool
        var limits: LowLimits

        init(_ snapshot: WidgetSnapshot?, _ options: NetworkOptions = NetworkOptions(), history: Bool = true, at date: Date = .now) {
            (self.date, usage, fee) = (date, snapshot?.usage, snapshot?.networkBalance)
            if history, usage != nil {
                readings = snapshot?.isDemo == true ? SampleData.traffic(now: date) : TrafficLog().load()
            }
            limits = snapshot?.limits ?? LowLimits()
            offersRecharge = NetworkUsage.offersRecharge(fee, always: options.showsRecharge, whenLow: options.showsWhenLow, at: date, within: limits.networkDays)
        }

        static func sample(_ options: NetworkOptions = NetworkOptions()) -> Entry {
            Entry(WidgetSnapshot(network: SampleData.network(now: .now), usage: SampleData.usage(now: .now), isDemo: true), options)
        }
    }

    struct Provider: AppIntentTimelineProvider {
        var daily = false

        func placeholder(in context: Context) -> Entry { .sample() }

        func snapshot(for configuration: NetworkOptions, in context: Context) async -> Entry {
            let entry = Entry(SharedStore().load(), configuration, history: daily || context.family == .systemLarge)
            return entry.usage == nil && context.isPreview ? .sample(configuration) : entry
        }

        func timeline(for configuration: NetworkOptions, in context: Context) async -> Timeline<Entry> {
            let log = ReloadLog(), saved = SharedStore().load(), isQuick = log.isForWater()
            let next = isQuick ? WidgetSnapshot.nextRefresh(after: .now, readAt: saved?.usage?.readAt) : WidgetSnapshot.nextRefresh(after: .now)
            let isAutomatic = log.begin(.network, widget: "\(context.family)", next: next)
            let snapshot = isQuick ? saved : await NetworkFeed.shared.latest(isAutomatic: isAutomatic)
            let now = Date.now, refresh = isQuick ? next : WidgetSnapshot.nextRefresh(after: now)
            let history = daily || context.family == .systemLarge
            var entries = [Entry(snapshot, configuration, history: history, at: now)]
            // 夜间暂停联网，零点仍要让今天的柱子移到昨天。
            if let midnight = SchoolCalendar.calendar.dateInterval(of: .day, for: now)?.end, midnight < refresh {
                entries.append(Entry(snapshot, configuration, history: history, at: midnight))
            }
            return Timeline(entries: entries, policy: .after(refresh))
        }
    }
}

struct TrafficWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetKind.traffic, intent: NetworkOptions.self, provider: NetworkWidget.Provider(daily: true)) { entry in
            NetworkEntryView(entry: entry, daily: true)
        }
        .configurationDisplayName("每日流量")
        .description("今天用了多少流量、网费约多少，以及最近每天的用量。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct NetworkEntryView: View {
    var entry: NetworkWidget.Entry
    var daily = false
    @Environment(\.widgetFamily) private var family

    var body: some View {
        NetworkWidgetContent(usage: entry.usage, fee: entry.fee, readings: entry.readings, daily: daily, offersRecharge: entry.offersRecharge, limits: entry.limits, now: entry.date, family: family)
            .containerBackground(for: .widget) { Color(uiColor: .secondarySystemGroupedBackground) }
            .widgetURL(AppLink.network.url)
    }
}
