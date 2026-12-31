import SwiftUI

private extension UsageMetric {
    var period: String { self == .annualSpending ? "过去\(SpendingHistory.monthCount)个月" : "最近两周" }
}

/// 玉兰卡、电量和校园网共用同一个探针。
struct UsageHistory: View {
    var days: [DailyUse.Day]
    var fees: [DailyUse.Day]?
    var year: SpendingHistory.Year?
    var tint: Color
    @Environment(\.compactOverview) private var compact
    @State private var alternate = false
    @State private var selection: Date?

    private var metric: UsageMetric {
        if year != nil { return alternate ? .annualSpending : .spending }
        return fees == nil ? .power : alternate ? .fee : .traffic
    }
    private var series: [DailyUse.Day] { alternate ? year?.months ?? fees ?? days : days }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : year == nil ? 14 : 8) {
            HStack {
                Text(metric.period).font(.headline).lineLimit(1).minimumScaleFactor(0.75)
                Spacer()
                if fees != nil || year != nil {
                    Picker(year == nil ? "每日用量" : "支出周期", selection: $alternate) {
                        Text(year == nil ? "流量" : "日支出").tag(false)
                        Text(year == nil ? "网费" : "年支出").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: alternate) { if year != nil { selection = nil } }
                    .frame(maxWidth: 146)
                }
            }
            UsageProbe(series: series, metric: metric, tint: tint, selection: $selection,
                       height: compact ? 78 : year == nil ? 120 : 94, total: alternate ? year?.totalText : nil)
            if year == nil, !series.contains(where: { $0.used != nil }) {
                Text("正在记录，取得下次读数后可查看用量。").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .card(padding: compact ? 14 : year == nil ? 20 : 16)
        #if DEBUG
        .onAppear {
            if year != nil, UserDefaults.standard.bool(forKey: "startAnnualSpending") { alternate = true }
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
    var total: String?
    @Environment(\.layoutDirection) private var direction
    private let spacing: CGFloat = 6
    private var selected: DailyUse.Day? { series.first { $0.date == selection } }

    private var readout: (title: String, value: String) {
        if let selected { return (metric.dateName(selected.date), metric.text(selected.used)) }
        if let total { return ("总支出", total) }
        return ("今日" + metric.title, metric.text(series.last?.used))
    }

    var body: some View {
        let display = readout
        VStack(spacing: 10) {
            HStack {
                Text(display.title)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Text(display.value)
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
                    .accessibilityValue(display.title + "，" + display.value)
                    .accessibilityAdjustableAction { change in
                        if total != nil, selected == nil {
                            selection = change == .increment ? series.first?.date : series.last?.date
                            return
                        }
                        let index = series.firstIndex { $0.date == selection } ?? series.count - 1
                        let next = index + (change == .increment ? 1 : -1)
                        if series.indices.contains(next) { selection = series[next].date }
                    }
            }
            .frame(height: height)
        }
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func select(_ x: CGFloat, width: CGFloat) {
        let position = direction == .rightToLeft ? width - x : x
        selection = DailyUse.selection(in: series, x: position, width: width, spacing: spacing)
    }
}
