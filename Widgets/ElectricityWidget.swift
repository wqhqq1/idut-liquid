import SwiftUI
import WidgetKit

/// 宿舍还剩多少电，最近每天用多少。
struct ElectricityWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetKind.electricity, intent: ElectricityOptions.self, provider: Provider()) { entry in
            ElectricityEntryView(entry: entry)
        }
        .configurationDisplayName("电费")
        .description("宿舍还剩多少电，最近每天用多少，约够几天。加上以后长按它，点“编辑小组件”，可以选什么时候显示充值按钮。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }

    struct Entry: TimelineEntry {
        var date: Date
        var power: Electricity?
        var readings: [PowerReading]
        var isLow: Bool
        var offersRecharge: Bool

        init(_ snapshot: WidgetSnapshot?, _ readings: [PowerReading], _ options: ElectricityOptions = ElectricityOptions(), at date: Date = .now) {
            (self.date, power, self.readings) = (date, snapshot?.electricity, readings)
            isLow = snapshot?.isLow(.electricity, at: date) == true
            offersRecharge = options.showsRecharge || options.showsWhenLow && isLow
        }

        /// 演示模式里的用量也是编的。
        static func current(_ snapshot: WidgetSnapshot?, _ options: ElectricityOptions) -> Entry {
            Entry(snapshot, snapshot?.isDemo == true ? SampleData.readings(now: .now) : PowerLog().load(), options)
        }

        static func sample(_ options: ElectricityOptions = ElectricityOptions()) -> Entry {
            Entry(WidgetSnapshot(electricity: SampleData.electricity(now: .now)), SampleData.readings(now: .now), options)
        }
    }

    struct Provider: AppIntentTimelineProvider {
        func placeholder(in context: Context) -> Entry { .sample() }

        func snapshot(for configuration: ElectricityOptions, in context: Context) async -> Entry {
            let entry = Entry.current(SharedStore().load(), configuration)
            return entry.power == nil && context.isPreview ? .sample(configuration) : entry
        }

        func timeline(for configuration: ElectricityOptions, in context: Context) async -> Timeline<Entry> {
            let isAutomatic = ReloadLog().begin(.electricity, widget: "\(context.family)", next: WidgetSnapshot.nextRefresh(after: .now))
            let snapshot = await ElectricityFeed.shared.latest(isAutomatic: isAutomatic)
            return Timeline(entries: [Entry.current(snapshot, configuration)], policy: .after(WidgetSnapshot.nextRefresh(after: .now)))
        }
    }
}

private struct ElectricityEntryView: View {
    var entry: ElectricityWidget.Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        ElectricityWidgetContent(power: entry.power, readings: entry.readings, isLow: entry.isLow, offersRecharge: entry.offersRecharge, now: entry.date, family: family)
            .containerBackground(for: .widget) { Color(uiColor: .secondarySystemGroupedBackground) }
            .widgetURL(AppLink.electricity.url)
    }
}
