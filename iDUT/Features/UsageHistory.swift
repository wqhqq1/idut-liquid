import SwiftUI

/// 电量和校园网共用同一个探针。切换流量和网费时保留选中的日期。
struct UsageHistory: View {
    var days: [DailyUse.Day]
    var fees: [DailyUse.Day]?
    var tint: Color
    @State private var showsFee = false
    @State private var selection: Date?
    @Environment(\.layoutDirection) private var direction

    private var metric: UsageMetric { fees == nil ? .power : showsFee ? .fee : .traffic }
    private var series: [DailyUse.Day] { showsFee ? fees ?? days : days }
    private var selected: DailyUse.Day? { series.first { $0.date == selection } }
    private let spacing: CGFloat = 6

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("最近两周").font(.headline)
                Spacer()
                if fees != nil {
                    Picker("每日用量", selection: $showsFee) {
                        Text("流量").tag(false)
                        Text("网费").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 146)
                }
            }
            HStack {
                Text(selected.map { SchoolCalendar.monthDay($0.date) } ?? "今日" + metric.title)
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
                DailyBars(days: series, metric: metric, tint: tint, spacing: spacing, showsDays: true, selection: selected?.date)
                    .contentShape(Rectangle())
                    .onTapGesture { point in select(point.x, width: proxy.size.width) }
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 10).onChanged { drag in
                            guard abs(drag.translation.width) > abs(drag.translation.height) else { return }
                            select(drag.location.x, width: proxy.size.width)
                        }
                    )
                    .accessibilityLabel("最近两周" + metric.title)
                    .accessibilityValue(valueDescription)
                    .accessibilityAdjustableAction { change in
                        let index = series.firstIndex { $0.date == selection } ?? series.count - 1
                        let next = index + (change == .increment ? 1 : -1)
                        if series.indices.contains(next) { selection = series[next].date }
                    }
            }
            .frame(height: 120)
            if !series.contains(where: { $0.used != nil }) {
                Text("正在记录，取得下次读数后可查看用量。").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .card(padding: 20)
        .sensoryFeedback(.selection, trigger: selection)
    }

    private var valueDescription: String {
        guard let day = selected ?? series.last else { return "暂无记录" }
        return SchoolCalendar.monthDay(day.date) + "，" + metric.text(day.used)
    }

    private func select(_ x: CGFloat, width: CGFloat) {
        let position = direction == .rightToLeft ? width - x : x
        selection = DailyUse.selection(in: series, x: position, width: width, spacing: spacing)
    }
}
