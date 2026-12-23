import ActivityKit
import SwiftUI
import WidgetKit

struct ClassLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ClassAttributes.self) { context in
            let _ = IslandProbe.seen("锁屏", context.attributes.alert, context.state, isStale: context.isStale)
            ClassBanner(alert: context.attributes.alert, hasBegun: context.state.hasBegun, isOver: context.isStale)
                .activityBackgroundTint(Color(red: 0.05, green: 0.15, blue: 0.29).opacity(0.72))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(AppLink.timetable.url)
        } dynamicIsland: { context in
            let alert = context.attributes.alert, isOver = context.isStale
            let _ = IslandProbe.seen("灵动岛", alert, context.state, isStale: isOver)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Text(alert.name).font(.headline).padding(.leading, 6) }
                DynamicIslandExpandedRegion(.trailing) {
                    if !isOver { ClassCountdown(alert: alert, hasBegun: context.state.hasBegun).foregroundStyle(Palette.lesson).frame(maxWidth: 80).padding(.trailing, 6) }
                }
                DynamicIslandExpandedRegion(.bottom) { Text(alert.room ?? "").font(.title2.weight(.bold)) }
            } compactLeading: {
                if !isOver { Text(alert.room ?? alert.name).font(.caption.weight(.semibold)).foregroundStyle(Palette.lesson).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: 72) }
            } compactTrailing: {
                if !isOver { ClassCountdown(alert: alert, hasBegun: context.state.hasBegun).font(.caption.weight(.semibold)).foregroundStyle(Palette.lesson).frame(maxWidth: 46) }
            } minimal: {
                if !isOver { Image(systemName: "book.fill").foregroundStyle(Palette.lesson) }
            }
            .keylineTint(Palette.lesson)
            .widgetURL(AppLink.timetable.url)
        }
    }
}
