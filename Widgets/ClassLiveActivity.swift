import ActivityKit
import SwiftUI
import WidgetKit

/// 课前到点自己上岛。下课那一刻换成“下课了”，一分钟后由应用收掉。应用这时多半睡着，要靠 WakeCall 叫醒。
struct ClassLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ClassAttributes.self) { context in
            ClassActivityView(alert: context.attributes.alert, phase: context.state.phase(isStale: context.isStale))
                .widgetURL(AppLink.timetable.url)
        } dynamicIsland: { context in
            let alert = context.attributes.alert, phase = context.state.phase(isStale: context.isStale), isOver = phase == .over
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    if !isOver { ClassRing(alert: alert, phase: phase).frame(width: 80, height: 80).padding(.leading, 4) }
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
                if isOver {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.lesson)
                } else {
                    ClassRing(alert: alert, phase: phase, showsTime: false).frame(width: 22, height: 22)
                }
            } compactTrailing: {
                Text(isOver ? "下课了" : alert.name).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: 84)
            } minimal: {
                if isOver {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.lesson)
                } else {
                    ClassRing(alert: alert, phase: phase, showsTime: false)
                }
            }
            .keylineTint(isOver ? nil : phase == .before ? Palette.soon : Palette.lesson)
            .widgetURL(AppLink.timetable.url)
        }
        .supplementalActivityFamilies([.small])
    }
}

private struct ClassActivityView: View {
    var alert: ClassAlert
    var phase: ClassPhase
    @Environment(\.activityFamily) private var family

    var body: some View {
        switch family {
        case .small: ClassCompactCard(alert: alert, phase: phase)
        default:
            ClassBanner(alert: alert, phase: phase)
                .activityBackgroundTint(Color(red: 0.05, green: 0.15, blue: 0.29).opacity(0.72))
                .activitySystemActionForegroundColor(.white)
        }
    }
}
