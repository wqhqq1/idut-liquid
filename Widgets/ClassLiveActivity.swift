import ActivityKit
import SwiftUI
import WidgetKit

/// 课前到点自己上岛。应用在后台时没法准时把它收掉，所以约好下课一分钟后叫醒它来收；没约上的，下课那一刻先把内容清空，等应用下次被叫醒再真正结束。
struct ClassLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ClassAttributes.self) { context in
            ClassActivityView(alert: context.attributes.alert, hasBegun: context.state.hasBegun, isOver: context.isStale)
                .widgetURL(AppLink.timetable.url)
        } dynamicIsland: { context in
            let alert = context.attributes.alert, hasBegun = context.state.hasBegun, isOver = context.isStale
            let staysAfterEnd = context.state.staysAfterEnd == true
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    if !isOver { ClassRing(alert: alert, hasBegun: hasBegun).frame(width: 80, height: 80).padding(.leading, 4) }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if !isOver {
                        VStack(alignment: .trailing, spacing: 4) {
                            ClassDetails(alert: alert, alignment: .trailing)
                            CloseClassButton()
                        }
                        .padding(.trailing, 4)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if isOver { ClassOverRow(alert: alert).padding(.horizontal, 6) }
                }
            } compactLeading: {
                if !isOver {
                    ClassRing(alert: alert, hasBegun: hasBegun, showsTime: false).frame(width: 22, height: 22)
                } else if staysAfterEnd {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.lesson)
                }
            } compactTrailing: {
                if !isOver || staysAfterEnd {
                    Text(isOver ? "下课了" : alert.name).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: 84)
                }
            } minimal: {
                if !isOver {
                    ClassRing(alert: alert, hasBegun: hasBegun, showsTime: false)
                } else if staysAfterEnd {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.lesson)
                }
            }
            .keylineTint(isOver ? nil : Palette.lesson)
            .widgetURL(AppLink.timetable.url)
        }
        .supplementalActivityFamilies([.small])
    }
}

private struct ClassActivityView: View {
    var alert: ClassAlert
    var hasBegun: Bool
    var isOver: Bool
    @Environment(\.activityFamily) private var family

    var body: some View {
        switch family {
        case .small: ClassCompactCard(alert: alert, hasBegun: hasBegun, isOver: isOver)
        default:
            ClassBanner(alert: alert, hasBegun: hasBegun, isOver: isOver)
                .activityBackgroundTint(Color(red: 0.05, green: 0.15, blue: 0.29).opacity(0.72))
                .activitySystemActionForegroundColor(.white)
        }
    }
}
