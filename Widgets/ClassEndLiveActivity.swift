import ActivityKit
import SwiftUI
import WidgetKit

/// 下课一分钟后弹一下，只为了让系统叫醒应用。应用醒来就会把它和刚下课的那节一起收掉，万一没醒来，半分钟后内容也会清空。
struct ClassEndLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ClassEndAttributes.self) { context in
            ClassEndRow(alert: context.attributes.alert)
                .padding(16)
                .activityBackgroundTint(Color(red: 0.05, green: 0.15, blue: 0.29).opacity(0.72))
                .widgetURL(AppLink.timetable.url)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    if !context.isStale { ClassEndRow(alert: context.attributes.alert).padding(.horizontal, 6) }
                }
            } compactLeading: {
                EmptyView()
            } compactTrailing: {
                EmptyView()
            } minimal: {
                EmptyView()
            }
            .widgetURL(AppLink.timetable.url)
        }
        .supplementalActivityFamilies([.small])
    }
}
