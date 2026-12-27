import SwiftUI
import WidgetKit

enum UsageMetric {
    case power, traffic, fee

    var title: String {
        switch self {
        case .power: "用电"
        case .traffic: "流量"
        case .fee: "网费"
        }
    }

    func text(_ amount: Double?) -> String {
        guard let amount else { return "暂无记录" }
        switch self {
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
    var selection: Date?

    var body: some View {
        let most = max(days.compactMap(\.used).max() ?? 0, 0.001)
        HStack(alignment: .bottom, spacing: spacing) {
            ForEach(days) { day in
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
                        Text(String(SchoolCalendar.weekdayName(SchoolCalendar.weekday(of: day.date)).suffix(1)))
                            .font(.system(size: 10, weight: selected ? .bold : .medium))
                            .foregroundStyle(selected ? AnyShapeStyle(tint) : AnyShapeStyle(.secondary))
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("最近 \(days.count) 天的\(metric.title)：" + days.map { "\(SchoolCalendar.monthDay($0.date)) \(metric.text($0.used))" }.joined(separator: "，"))
    }
}
