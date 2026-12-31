import ActivityKit
import SwiftUI
import WidgetKit

struct WaterCodeLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WaterCodeAttributes.self) { context in
            WaterCodeActivityView(code: context.state.code, bath: context.state.bath, isExpired: context.isStale)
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
                DynamicIslandExpandedRegion(.bottom) {
                    WaterCodeIslandBody(code: code, bath: context.state.bath, isExpired: context.isStale)
                }
            } compactLeading: {
                CompactBathIndicator(bath: context.isStale ? nil : context.state.bath)
            } compactTrailing: {
                CompactWaterDigits(code: code, expired: context.isStale)
            } minimal: {
                CompactBathIndicator(bath: context.isStale ? nil : context.state.bath)
            }
            .keylineTint(Palette.water)
            .widgetURL(AppLink.waterCode.url)
        }
        // 声明小尺寸后，Apple Watch 的智能叠放会用专门的布局，不再只是把灵动岛两端拼起来。
        .supplementalActivityFamilies([.small])
    }
}

/// 收起和并列显示时，在圆环里保留空位数。零空位只画底圈，避免圆头留下一小段亮色。
private struct CompactBathIndicator: View {
    var bath: BathReading?

    var body: some View {
        if let bath, let values = bath.availability {
            ZStack {
                Circle().stroke(Palette.water.opacity(0.28), lineWidth: 2.5)
                if values.free > 0 {
                    Circle().trim(from: 0, to: values.fraction)
                        .stroke(Palette.water, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                Text(String(values.free))
                    .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.horizontal, 2)
                    .contentTransition(.numericText())
            }
            .padding(1.5)
            .frame(width: 22, height: 22)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(bath.activityLabel)
        } else if let bath, let free = bath.free, !bath.isClosed, bath.total == nil {
            Text("余\(free)")
                .font(.system(size: 10, weight: .semibold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.65).frame(maxWidth: 24)
                .foregroundStyle(Palette.water)
                .accessibilityLabel(bath.activityLabel)
        } else {
            Image(systemName: "shower.fill").foregroundStyle(Palette.water)
        }
    }
}

/// 竖向灵动岛的另一端也很窄，较长的码分两行读，避免末位被截掉。
private struct CompactWaterDigits: View {
    var code: WaterCode
    var expired: Bool
    @Environment(\.compactIslandHasLimitedWidth) private var limitedWidth

    var body: some View {
        Group {
            if limitedWidth {
                VStack(spacing: 0) {
                    if expired {
                        Text("已停用")
                    } else if code.digits.count > 4 {
                        let split = (code.digits.count + 1) / 2
                        Text(String(code.digits.prefix(split)))
                        Text(String(code.digits.dropFirst(split)))
                    } else {
                        Text(code.digits)
                    }
                }
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 27).padding(.horizontal, 2)
            } else {
                Text(expired ? "已停用" : code.digits)
                    .font(.system(.body, design: .rounded).weight(.bold))
                    .frame(maxWidth: 76)
            }
        }
        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        .foregroundStyle(Palette.water)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(expired ? "已停用" : "用水码 " + code.digits.map(String.init).joined(separator: " "))
    }
}

private struct WaterCodeActivityView: View {
    var code: WaterCode
    var bath: BathReading?
    var isExpired: Bool
    @Environment(\.activityFamily) private var family

    var body: some View {
        switch family {
        case .small: WaterCodeCompactCard(code: code, bath: bath, isExpired: isExpired)
        default:
            WaterCodeBanner(code: code, bath: bath, isExpired: isExpired)
                .activityBackgroundTint(Color(red: 0.05, green: 0.15, blue: 0.29).opacity(0.72))
                .activitySystemActionForegroundColor(.white)
        }
    }
}
