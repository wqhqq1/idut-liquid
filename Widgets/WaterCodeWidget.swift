import SwiftUI
import WidgetKit

/// 锁屏上的用水码按钮，点一下就读取或申请，然后上岛。
struct WaterCodeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.water, provider: Provider()) { entry in
            WaterCodeLockButton(notice: entry.notice, isShown: entry.isShown)
                .containerBackground(for: .widget) { Color.clear }
                .widgetURL(AppLink.waterCode.url)
        }
        .configurationDisplayName("洗浴用水码")
        .description("点一下，今天的用水码就会出现在灵动岛上。")
        .supportedFamilies([.accessoryCircular])
    }

    struct Entry: TimelineEntry {
        var date: Date
        var notice: String?
        var isShown = false
    }

    struct Provider: TimelineProvider {
        func placeholder(in context: Context) -> Entry { Entry(date: .now) }

        func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(Entry(date: .now)) }

        func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
            let snapshot = SharedStore().load(), now = Date.now
            let changes = [snapshot?.waterNotice?.endsAt, snapshot?.waterShownUntil].compactMap { $0 }.filter { $0 > now }.sorted()
            let entries = ([now] + changes).map { date in
                Entry(date: date, notice: snapshot?.waterNotice?.text(at: date), isShown: snapshot?.showsWater(at: date) ?? false)
            }
            completion(Timeline(entries: entries, policy: .never))
        }
    }
}
