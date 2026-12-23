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
                    if !isOver {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(alert.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                            Text(alert.place).font(.title2.weight(.bold)).lineLimit(1).minimumScaleFactor(0.5)
                        }
                        .padding(.leading, 6)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if !isOver {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(alert.caption(hasBegun: hasBegun)).font(.caption).foregroundStyle(.secondary)
                            ClassCountdown(alert: alert, hasBegun: hasBegun).font(.title2.weight(.semibold)).frame(maxWidth: 100, alignment: .trailing)
                        }
                        .padding(.trailing, 6)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if isOver {
                        ClassOverRow(alert: alert).padding(.horizontal, 6)
                    } else {
                        HStack(spacing: 14) {
                            ClassProgress(alert: alert)
                            CloseClassButton()
                        }
                        .padding(.horizontal, 6)
                    }
                }
            } compactLeading: {
                if !isOver || staysAfterEnd {
                    Text(alert.place).font(.caption.weight(.semibold)).foregroundStyle(isOver ? .white : Palette.lesson).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: 76)
                }
            } compactTrailing: {
                if !isOver {
                    ClassCountdown(alert: alert, hasBegun: hasBegun).font(.caption.weight(.semibold)).frame(maxWidth: 48)
                } else if staysAfterEnd {
                    Text("下课了").font(.caption.weight(.semibold)).foregroundStyle(Palette.lesson)
                }
            } minimal: {
                if !isOver || staysAfterEnd { Image(systemName: "book.fill").foregroundStyle(Palette.lesson) }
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
