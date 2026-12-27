import AppIntents
import SwiftUI
import WidgetKit

/// 剩下的电，大字。
struct PowerFigure: View {
    var power: Electricity
    var size: CGFloat
    var isLow: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text("剩").font(.system(size: size * 0.44, weight: .semibold)).foregroundStyle(.secondary)
            Text(Electricity.text(power.degrees)).font(.system(size: size, weight: .bold, design: .rounded)).contentTransition(.numericText())
            Text("度").font(.system(size: size * 0.44, weight: .semibold)).foregroundStyle(.secondary)
            if isLow { LowMark(size: size * 0.5) }
        }
        .foregroundStyle(isLow ? AnyShapeStyle(Palette.warning) : AnyShapeStyle(.primary))
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .accessibilityElement(children: .combine)
    }
}

/// 电量的几句话。
enum PowerText {
    static func days(_ power: Electricity, _ use: PowerUse) -> String { use.daysLeft(power.degrees).map { "约可用 \($0) 天" } ?? "正在统计用量" }
    static func perDay(_ use: PowerUse) -> String? { use.perDay.map { "日均 \(Electricity.text($0)) 度" } }
}

/// 电费小组件的内容。
struct ElectricityWidgetContent: View {
    var power: Electricity?
    var readings: [PowerReading]
    var isLow = false
    /// 放不放充值按钮。锁屏上没有。
    var offersRecharge = true
    var now: Date
    var family: WidgetFamily

    private var use: PowerUse { PowerUse(readings, now: now) }
    private var tint: Color { isLow ? Palette.warning : Palette.power }

    var body: some View {
        if let power {
            switch family {
            case .accessoryInline: Label("剩 \(Electricity.text(power.degrees)) 度电", systemImage: symbol)
            case .accessoryCircular: circle(power)
            case .accessoryRectangular: rectangle(power)
            case .systemMedium: medium(power)
            default: small(power)
            }
        } else {
            WidgetNotice(family: family, symbol: "bolt.fill", title: "暂无电量")
        }
    }

    private func small(_ power: Electricity) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("电费").font(.subheadline.weight(.semibold))
                Spacer()
                refresh
            }
            Spacer(minLength: 2)
            PowerFigure(power: power, size: 32, isLow: isLow)
            Spacer(minLength: 3)
            DailyBars(days: use.days, metric: .power, tint: tint).frame(height: 20)
            Spacer(minLength: 4)
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(PowerText.days(power, use)).font(.caption.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    faint(offersRecharge ? time(power) : updated(power))
                }
                if offersRecharge {
                    Spacer(minLength: 0)
                    recharge
                }
            }
        }
    }

    private func medium(_ power: Electricity) -> some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 0) {
                Text("电费").font(.subheadline.weight(.semibold)).frame(height: 30)
                Spacer(minLength: 0)
                PowerFigure(power: power, size: 36, isLow: isLow)
                Spacer(minLength: 4)
                Text(PowerText.days(power, use)).font(.caption.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                faint(updated(power))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("最近 7 天").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    refresh
                }
                DailyBars(days: use.days, metric: .power, tint: tint, spacing: 7, showsDays: true).frame(maxHeight: .infinity)
                HStack(spacing: 6) {
                    faint(PowerText.perDay(use) ?? "满一天后显示日均")
                    if offersRecharge {
                        Spacer(minLength: 0)
                        recharge
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func faint(_ text: String) -> some View {
        Text(text).font(.caption2).foregroundStyle(.secondary).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
    }

    private var recharge: some View { RechargeLink(link: .electricityFee, tint: tint, fill: tint.opacity(0.16)) }

    private var refresh: some View {
        Button(intent: RefreshElectricityIntent()) {
            Image(systemName: "arrow.clockwise").font(.footnote.weight(.semibold)).frame(width: 30, height: 30).background(.fill.tertiary, in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("刷新电量")
    }

    // MARK: 锁屏

    private var symbol: String { isLow ? "exclamationmark.circle.fill" : "bolt.fill" }

    private func circle(_ power: Electricity) -> some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Image(systemName: symbol).font(.caption2).lockEdge()
                Text("\(Int(power.degrees.rounded()))").font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit().lockFigure().widgetAccentable()
                Text("度").font(.caption2).lockEdge()
            }
            .padding(6)
        }
        .lockRound()
        .accessibilityElement()
        .accessibilityLabel("剩余电量 \(Electricity.text(power.degrees)) 度")
    }

    private func rectangle(_ power: Electricity) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Label("电费", systemImage: symbol).font(.caption.weight(.medium)).lockEdge()
            Text("剩 \(Electricity.text(power.degrees)) 度").font(.system(.title2, design: .rounded).weight(.semibold)).monospacedDigit().lockFigure().widgetAccentable()
            Text(use.daysLeft(power.degrees) == nil ? updated(power) : PowerText.days(power, use)).font(.caption2).monospacedDigit().foregroundStyle(.secondary).lockEdge()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lockRow()
    }

    private func time(_ power: Electricity) -> String {
        SchoolCalendar.days(from: power.readAt, to: now) == 0 ? SchoolCalendar.time(power.readAt) : SchoolCalendar.monthDay(power.readAt)
    }

    private func updated(_ power: Electricity) -> String {
        let day = SchoolCalendar.days(from: power.readAt, to: now) == 0 ? "" : SchoolCalendar.monthDay(power.readAt) + " "
        return "\(day)\(SchoolCalendar.time(power.readAt)) 更新"
    }
}
