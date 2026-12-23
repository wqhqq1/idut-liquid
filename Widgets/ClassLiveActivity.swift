import ActivityKit
import SwiftUI
import WidgetKit

/// 课前到点自己上岛。应用在后台时没法准时把它收掉，所以下课那一刻先把内容清空，等应用下次被叫醒再真正结束。
struct ClassLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ClassAttributes.self) { context in
            let _ = Trying.draw("锁屏", context.attributes.alert, context.isStale)
            ClassActivityView(alert: context.attributes.alert, hasBegun: context.state.hasBegun, isOver: context.isStale)
                .widgetURL(AppLink.timetable.url)
        } dynamicIsland: { context in
            let alert = context.attributes.alert, hasBegun = context.state.hasBegun, isOver = context.isStale
            let _ = Trying.draw("灵动岛", alert, isOver)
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
                if alert.teachers == "3" { Text("教室") } else if !isOver {
                    Text(alert.place).font(.caption.weight(.semibold)).foregroundStyle(Palette.lesson).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: 76)
                }
            } compactTrailing: {
                if alert.teachers == "3" { Text("上课") } else if !isOver { ClassCountdown(alert: alert, hasBegun: hasBegun).font(.caption.weight(.semibold)).frame(maxWidth: 48) }
            } minimal: {
                if !isOver { Image(systemName: "book.fill").foregroundStyle(Palette.lesson) }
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
