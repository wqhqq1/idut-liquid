import SwiftUI
import WidgetKit

/// 锁屏上的用水码按钮，点一下就读取或申请，然后上岛。
struct WaterCodeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.water, provider: Provider()) { entry in
            WaterCodeLockButton(notice: entry.notice)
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
    }

    struct Provider: TimelineProvider {
        func placeholder(in context: Context) -> Entry { Entry(date: .now) }

        func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(Entry(date: .now)) }

        func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
            let notice = SharedStore().load()?.waterNotice, now = Date.now
            guard let notice, let text = notice.text(at: now) else {
                return completion(Timeline(entries: [Entry(date: now)], policy: .never))
            }
            completion(Timeline(entries: [Entry(date: now, notice: text), Entry(date: notice.endsAt)], policy: .never))
        }
    }
}
