import ActivityKit
import SwiftUI
import WidgetKit

struct WaterCodeLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WaterCodeAttributes.self) { context in
            WaterCodeActivityView(code: context.state.code, isExpired: context.isStale)
                .widgetURL(AppLink.waterCode.url)
        } dynamicIsland: { context in
            let code = context.state.code
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("用水码", systemImage: "shower.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.water)
                        .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.isStale ? "已停用" : code.validityText).font(.caption).foregroundStyle(.secondary).padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) { WaterCodeIslandBody(code: code, isExpired: context.isStale) }
            } compactLeading: {
                Image(systemName: "shower.fill").foregroundStyle(Palette.water)
            } compactTrailing: {
                Text(context.isStale ? "已停用" : code.digits)
                    .font(.system(.body, design: .rounded).weight(.bold).monospacedDigit())
                    .foregroundStyle(Palette.water)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: 76)
            } minimal: {
                Image(systemName: "shower.fill").foregroundStyle(Palette.water)
            }
            .keylineTint(Palette.water)
            .widgetURL(AppLink.waterCode.url)
        }
        // 声明小尺寸后，Apple Watch 的智能叠放会用专门的布局，不再只是把灵动岛两端拼起来。
        .supplementalActivityFamilies([.small])
    }
}

private struct WaterCodeActivityView: View {
    var code: WaterCode
    var isExpired: Bool
    @Environment(\.activityFamily) private var family

    var body: some View {
        switch family {
        case .small: WaterCodeCompactCard(code: code, isExpired: isExpired)
        default:
            WaterCodeBanner(code: code, isExpired: isExpired)
                .activityBackgroundTint(Color(red: 0.05, green: 0.15, blue: 0.29).opacity(0.72))
                .activitySystemActionForegroundColor(.white)
        }
    }
}
