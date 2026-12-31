import SwiftUI
import WidgetKit

extension EnvironmentValues {
    @Entry var chartCycle = 0
}

enum UsageMetric: String {
    case power, traffic, fee, spending
    // 保留旧的首页偏好值，升级后仍选中原来的图表。
    case annualSpending = "monthlySpending"

    var title: String {
        switch self {
        case .power: "用电"
        case .traffic: "流量"
        case .fee: "网费"
        case .spending, .annualSpending: "支出"
        }
    }

    func dateName(_ date: Date, short: Bool = false) -> String {
        if self == .annualSpending {
            let calendar = SchoolCalendar.calendar
            let month = String(calendar.component(.month, from: date))
            return short ? month : "\(calendar.component(.year, from: date))年" + month + "月"
        }
        return short ? String(SchoolCalendar.weekdayName(SchoolCalendar.weekday(of: date)).suffix(1)) : SchoolCalendar.monthDay(date)
    }

    func text(_ amount: Double?) -> String {
        guard let amount else { return "暂无记录" }
        switch self {
        case .spending, .annualSpending: return String(format: "¥%.2f", amount)
        case .power: return String(format: "%.2f 度", amount)
        case .traffic: return TrafficUse.text(amount)
        case .fee: return String(format: "约 ¥%.2f", amount)
        }
    }
}

/// 今天还没过完，颜色浅一些。还没开始记的那几天只留一条底。
struct DailyBars: View {
    var days: [DailyUse.Day]
    var metric: UsageMetric
    var tint: Color
    var spacing: CGFloat = 5
    var showsDays = false
    var labelStride = 1
    var selection: Date?
    var animates = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.chartCycle) private var cycle
    @State private var appeared: Int?
    @State private var visible = false

    var body: some View {
        let peak = days.compactMap(\.used).max()
        let most = max(peak ?? 0, 0.001)
        HStack(alignment: .bottom, spacing: spacing) {
            ForEach(days.enumerated(), id: \.element.id) { index, day in
                let selected = day.date == selection
                VStack(spacing: 3) {
                    GeometryReader { proxy in
                        let height = day.used.map { max(proxy.size.height * $0 / most, 3) } ?? 3
                        ZStack(alignment: .bottom) {
                            if selected {
                                Capsule().fill(tint.opacity(0.55)).frame(width: 2)
                            }
                            RoundedRectangle(cornerRadius: min(proxy.size.width / 3, 4), style: .continuous)
                                .fill(day.used == nil ? AnyShapeStyle(.fill.tertiary) : AnyShapeStyle(tint))
                                .opacity(selected ? 1 : selection != nil ? 0.32 : day.date == days.last?.date ? 0.45 : 1)
                                .frame(height: height)
                                .scaleEffect(x: 1, y: !animates || reduceMotion || appeared == cycle || day.used == nil ? 1 : 0, anchor: .bottom)
                                .widgetAccentable()
                                .overlay(alignment: .top) {
                                    if selected {
                                        Circle().fill(tint).overlay { Circle().stroke(.background, lineWidth: 2) }
                                            .frame(width: 9, height: 9).offset(y: -4)
                                    }
                                }
                        }
                        .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                    if showsDays {
                        Text(metric.dateName(day.date, short: true))
                            .font(.system(size: 10, weight: selected ? .bold : .medium))
                            .foregroundStyle(selected ? AnyShapeStyle(tint) : AnyShapeStyle(.secondary))
                            .fixedSize()
                            .frame(minWidth: 0, maxWidth: .infinity)
                            .opacity((days.count - 1 - index).isMultiple(of: labelStride) ? 1 : 0)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .onScrollVisibilityChange(threshold: 0.25) { if animates { visible = $0 } }
        .task(id: animates && visible && peak != nil ? cycle : nil) {
            guard animates, visible, appeared != cycle, peak != nil else { return }
            if reduceMotion { appeared = cycle; return }
            // 等第一帧排好高度，再从底部升起。刷新和移动探针不重复播放。
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled else { return }
            #if DEBUG
            if cycle > 0 && UserDefaults.standard.bool(forKey: "slowSky") {
                withAnimation(.linear(duration: 28)) { appeared = cycle }
                return
            }
            #endif
            withAnimation(.smooth(duration: 0.52)) { appeared = cycle }
        }
        .accessibilityElement()
        .accessibilityLabel("最近 \(days.count) \(metric == .annualSpending ? "个月" : "天")的\(metric.title)：" + days.map { "\(metric.dateName($0.date)) \(metric.text($0.used))" }.joined(separator: "，"))
    }
}
