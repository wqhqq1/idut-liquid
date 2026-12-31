import SwiftUI

private extension UsageMetric {
    var period: String { self == .monthlySpending ? "过去\(SpendingHistory.monthCount)个月" : "最近两周" }
}

/// 玉兰卡、电量和校园网共用同一个探针。
struct UsageHistory: View {
    var days: [DailyUse.Day]
    var fees: [DailyUse.Day]?
    var months: [DailyUse.Day]?
    var tint: Color
    @Environment(\.compactOverview) private var compact
    @State private var alternate = false
    @State private var selection: Date?

    private var metric: UsageMetric {
        if months != nil { return alternate ? .monthlySpending : .spending }
        return fees == nil ? .power : alternate ? .fee : .traffic
    }
    private var series: [DailyUse.Day] { alternate ? months ?? fees ?? days : days }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : months == nil ? 14 : 8) {
            HStack {
                Text(metric.period).font(.headline).lineLimit(1).minimumScaleFactor(0.75)
                Spacer()
                if fees != nil || months != nil {
                    Picker(months == nil ? "每日用量" : "支出周期", selection: $alternate) {
                        Text(months == nil ? "流量" : "日支出").tag(false)
                        Text(months == nil ? "网费" : "月支出").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: alternate) { if months != nil { selection = nil } }
                    .frame(maxWidth: 146)
                }
            }
            UsageProbe(series: series, metric: metric, tint: tint, selection: $selection, height: compact ? 78 : months == nil ? 120 : 94)
            if months == nil, !series.contains(where: { $0.used != nil }) {
                Text("正在记录，取得下次读数后可查看用量。").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .card(padding: compact ? 14 : months == nil ? 20 : 16)
        #if DEBUG
        .onAppear {
            if months != nil, UserDefaults.standard.bool(forKey: "startMonthlySpending") { alternate = true }
        }
        #endif
    }
}

/// 首页和详情页沿用相同的轻点、滑动和辅助功能操作。
struct UsageProbe: View {
    var series: [DailyUse.Day]
    var metric: UsageMetric
    var tint: Color
    @Binding var selection: Date?
    var height: CGFloat = 120
    @Environment(\.layoutDirection) private var direction
    private let spacing: CGFloat = 6
    private var selected: DailyUse.Day? { series.first { $0.date == selection } }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(selected.map { metric.dateName($0.date) } ?? (metric == .monthlySpending ? "本月" : "今日") + metric.title)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Text(metric.text((selected ?? series.last)?.used))
                    .fontWeight(.semibold).monospacedDigit()
                if selected != nil {
                    Button("取消选择", systemImage: "xmark") { selection = nil }
                        .labelStyle(.iconOnly).buttonStyle(.glass).controlSize(.small)
                }
            }
            .font(.subheadline)
            .frame(minHeight: 32)
            GeometryReader { proxy in
                DailyBars(days: series, metric: metric, tint: tint, spacing: spacing, showsDays: true, selection: selected?.date, animates: true)
                    .contentShape(Rectangle())
                    .onTapGesture { point in select(point.x, width: proxy.size.width) }
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 10).onChanged { drag in
                            guard abs(drag.translation.width) > abs(drag.translation.height) else { return }
                            select(drag.location.x, width: proxy.size.width)
                        }
                    )
                    .accessibilityLabel(metric.period + metric.title)
                    .accessibilityValue(valueDescription)
                    .accessibilityAdjustableAction { change in
                        let index = series.firstIndex { $0.date == selection } ?? series.count - 1
                        let next = index + (change == .increment ? 1 : -1)
                        if series.indices.contains(next) { selection = series[next].date }
                    }
            }
            .frame(height: height)
        }
        .sensoryFeedback(.selection, trigger: selection)
    }

    private var valueDescription: String {
        guard let day = selected ?? series.last else { return "暂无记录" }
        return metric.dateName(day.date) + "，" + metric.text(day.used)
    }

    private func select(_ x: CGFloat, width: CGFloat) {
        let position = direction == .rightToLeft ? width - x : x
        selection = DailyUse.selection(in: series, x: position, width: width, spacing: spacing)
    }
}
