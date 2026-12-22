import AppIntents
import SwiftUI
import WidgetKit

/// 小组件里的用水码按钮：读取或申请今天的码，然后上岛。停用的时段只写几点开放，按不动。
struct WaterCodeAction<Content: View>: View {
    var status: WaterCodeStatus
    @ViewBuilder var content: Content

    var body: some View {
        if status.canPress {
            // 应用在后台读取的这几秒，系统会把内容调淡，看得出按到了。
            Button(intent: ShowWaterCodeIntent()) { content.invalidatableContent() }
                .buttonStyle(.plain)
                .accessibilityLabel(status == .available ? "用水码，放到灵动岛" : "用水码 \(status.title)")
        } else {
            content.opacity(0.7)
        }
    }
}

/// 锁屏上的用水码小组件。
struct WaterCodeWidgetContent: View {
    var status: WaterCodeStatus
    var family: WidgetFamily

    var body: some View {
        WaterCodeAction(status: status) {
            if family == .accessoryCircular { circular } else { rectangular }
        }
    }

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 1) {
                Image(systemName: status == .failed ? "arrow.clockwise" : "shower.fill")
                    .font(status == .available ? .title3 : .caption.weight(.semibold))
                    .widgetAccentable()
                Text(short)
                    .font(.system(size: isReady ? 13 : 11, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(5)
        }
        .contentShape(.circle)
    }

    private var rectangular: some View {
        HStack(spacing: 8) {
            Image(systemName: "shower.fill").font(.title2).widgetAccentable()
            VStack(alignment: .leading, spacing: 0) {
                Text(isReady ? "用水码" : "洗浴用水码").font(.caption.weight(.medium))
                Text(isReady ? status.title : detail)
                    .font(.system(isReady ? .title2 : .subheadline, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .widgetAccentable()
                if case .ready(let code) = status { Text(code.validityText).font(.caption2).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    private var isReady: Bool { if case .ready = status { true } else { false } }

    private var short: String {
        switch status {
        case .closed(let time): time
        case .ready(let code): code.digits
        case .failed: "再试"
        case .available: "用水码"
        }
    }

    private var detail: String {
        switch status {
        case .failed: "没成功，点一下再试"
        case .available: "点一下上岛"
        default: status.title
        }
    }
}
