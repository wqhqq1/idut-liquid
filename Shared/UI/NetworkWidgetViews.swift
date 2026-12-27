import AppIntents
import SwiftUI
import WidgetKit

/// 流量条。实心是已经用掉的，浅色是照这样到月底会用到哪里，竖线是今天在这个月里的位置。
/// 实心没过竖线，就是用得不快。
struct PaceBar: View {
    var usage: NetworkUsage
    var now: Date
    var height: CGFloat = 10
    var reveal: CGFloat = 1

    static var calm: Color { Palette.dynamic(light: UIColor(red: 0, green: 0.49, blue: 0.53, alpha: 1), dark: UIColor(red: 0.27, green: 0.80, blue: 0.80, alpha: 1)) }
    static func tint(_ usage: NetworkUsage) -> Color { usage.pace == .fine ? calm : Palette.warning }

    var body: some View {
        let tint = Self.tint(usage), today = NetworkUsage.share(of: now)
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(tint.opacity(0.16)).frame(height: height)
                if let projected = usage.projectedGB {
                    Capsule().fill(tint.opacity(0.3)).frame(width: width * min(projected / usage.quotaGB, 1) * reveal, height: height)
                }
                Capsule().fill(tint).frame(width: max(width * usage.progress, height) * reveal, height: height).widgetAccentable()
                Capsule().fill(.primary).frame(width: 2.5, height: height + 8).offset(x: min(max(width * today - 1.25, 0), width - 2.5))
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: height + 8)
        .accessibilityElement()
        .accessibilityLabel("流量已用 \(Int((usage.progress * 100).rounded()))%，本月已过 \(Int((today * 100).rounded()))%")
    }
}

/// 剩下的流量，大字。超出以后改说超出了多少。
struct NetworkFigure: View {
    var usage: NetworkUsage
    var size: CGFloat

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(usage.isOver ? "超出" : "剩").font(.system(size: size * 0.44, weight: .semibold)).foregroundStyle(.secondary)
            Text(NetworkUsage.text(usage.isOver ? usage.extraGB : usage.leftGB))
                .font(.system(size: size, weight: .bold, design: .rounded))
                .foregroundStyle(usage.isOver ? AnyShapeStyle(Palette.warning) : AnyShapeStyle(.primary))
                .contentTransition(.numericText())
            Text("GB").font(.system(size: size * 0.44, weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .accessibilityElement(children: .combine)
    }
}

/// 网费一句话：余额，还够用几天。
enum NetworkFeeText {
    static func line(_ fee: String, now: Date) -> String {
        "网费 ¥\(fee)" + (NetworkUsage.days(for: fee, from: now).map { " · 可用 \($0) 天" } ?? "")
    }
}

/// 校园网小组件的内容。锁屏上只写流量，不写网费。
struct NetworkWidgetContent: View {
    var usage: NetworkUsage?
    var fee: String?
    var readings: [TrafficReading] = []
    var daily = false
    /// 放不放充值按钮。锁屏上没有。
    var offersRecharge = true
    var limits: LowLimits?
    var now: Date
    var family: WidgetFamily

    var body: some View {
        if let usage, usage.isCurrent(at: now) {
            switch family {
            case .accessoryInline: line(usage)
            case .accessoryCircular: circle(usage)
            case .accessoryRectangular: rectangle(usage)
            case .systemSmall where daily, .systemMedium where daily:
                history(usage)
            case .systemLarge:
                VStack(spacing: 14) {
                    medium(usage).frame(height: 134)
                    Divider()
                    history(usage)
                }
            case .systemMedium: medium(usage)
            default: small(usage)
            }
        } else {
            WidgetNotice(family: family, symbol: "wifi", title: usage == nil ? "暂无流量" : "本月待更新")
        }
    }

    private func history(_ usage: NetworkUsage) -> some View {
        let small = family == .systemSmall, large = family == .systemLarge
        let use = TrafficUse(readings, now: now, count: small ? 7 : 14)
        let today = use.days.last?.used, feeToday = use.fees.last?.used
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Text("今日流量").font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                if large {
                    faint("最近两周")
                } else {
                    if !small { faint(updated(usage)) }
                    refresh
                }
            }
            HStack(spacing: 4) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(today.map(TrafficUse.text) ?? "正在统计")
                        .font(.system(size: small ? 21 : 25, weight: .bold, design: .rounded))
                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                    if small, let feeToday { faint("网费 " + UsageMetric.fee.text(feeToday)) }
                }
                Spacer(minLength: 0)
                if !small, let feeToday { faint("今日网费 " + UsageMetric.fee.text(feeToday)) }
                if !large && offersRecharge { recharge }
            }
            DailyBars(days: use.days, metric: .traffic, tint: PaceBar.tint(usage), showsDays: !small)
            if large {
                HStack {
                    if let average = use.perDay { faint("日均 " + TrafficUse.text(average)) }
                    Spacer()
                    faint(String(format: "套餐费 ¥%.2f / 天", NetworkUsage.dailyFee(on: now)))
                }
            }
        }
    }

    private func small(_ usage: NetworkUsage) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("校园网").font(.subheadline.weight(.semibold))
                Spacer()
                refresh
            }
            Spacer(minLength: 2)
            NetworkFigure(usage: usage, size: 32)
            Spacer(minLength: 2)
            PaceBar(usage: usage, now: now)
            Spacer(minLength: 4)
            if offersRecharge {
                // 右边要放按钮，网费和够几天分两行写。
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 1) {
                        if let fee {
                            feeText("网费 ¥\(fee)")
                            faint([NetworkUsage.days(for: fee, from: now).map { "可用 \($0) 天" }, time(usage)].compactMap { $0 }.joined(separator: " · "))
                        } else {
                            faint(updated(usage))
                        }
                    }
                    Spacer(minLength: 0)
                    recharge
                }
            } else {
                if let fee { feeText(NetworkFeeText.line(fee, now: now)) }
                faint(updated(usage))
            }
        }
    }

    private func medium(_ usage: NetworkUsage) -> some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 0) {
                Text("校园网").font(.subheadline.weight(.semibold)).frame(height: 30)
                Spacer(minLength: 0)
                NetworkFigure(usage: usage, size: 32)
                Spacer(minLength: 2)
                PaceBar(usage: usage, now: now)
                Spacer(minLength: 4)
                Text("已用 \(NetworkUsage.text(usage.usedGB)) / \(NetworkUsage.text(usage.quotaGB)) GB").font(.caption.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                Text(updated(usage)).font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(usage.paceText).font(.subheadline.weight(.semibold)).foregroundStyle(usage.pace == .fine ? AnyShapeStyle(.primary) : AnyShapeStyle(Palette.warning))
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 4)
                    refresh
                }
                Spacer(minLength: 2)
                VStack(spacing: 5) {
                    if !usage.isOver { part("日均可用", "calendar", "\(NetworkUsage.text(usage.dailyGB(at: now))) GB") }
                    if let projected = usage.projectedGB { part("月底预计", "chart.line.uptrend.xyaxis", "\(NetworkUsage.text(projected)) GB") }
                    if let fee, !offersRecharge {
                        part("网费", "yensign.circle.fill", "¥\(fee)").privacySensitive()
                        if let day = NetworkUsage.lastDay(for: fee, from: now) { part("可用至", "hourglass", SchoolCalendar.monthDay(day), isLow: isLow) }
                    }
                }
                Spacer(minLength: 0)
                if offersRecharge {
                    HStack(spacing: 6) {
                        if let fee {
                            VStack(alignment: .leading, spacing: 1) {
                                feeText("网费 ¥\(fee)")
                                if let day = NetworkUsage.lastDay(for: fee, from: now) { faint("可用至 " + SchoolCalendar.monthDay(day)) }
                            }
                        }
                        Spacer(minLength: 0)
                        recharge
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func part(_ title: String, _ symbol: String, _ value: String, isLow: Bool = false) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.caption2).foregroundStyle(PaceBar.calm).frame(width: 18).widgetAccentable()
            Text(title).font(.caption)
            Spacer(minLength: 4)
            Text(value).font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(isLow ? AnyShapeStyle(Palette.warning) : AnyShapeStyle(.primary))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .accessibilityElement(children: .combine)
    }

    private var isLow: Bool { fee.map { NetworkUsage.isLow($0, at: now, within: (limits ?? LowLimits()).networkDays) } ?? false }

    private func feeText(_ text: String) -> some View {
        HStack(spacing: 3) {
            Text(text).font(.caption.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            if isLow { LowMark(size: 11) }
        }
        .foregroundStyle(isLow ? AnyShapeStyle(Palette.warning) : AnyShapeStyle(.primary))
        .privacySensitive()
    }

    private func faint(_ text: String) -> some View {
        Text(text).font(.caption2).foregroundStyle(.secondary).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
    }

    /// 底色用半透明的：桌面调成着色或透明时，系统只留透明度，实色底会把字盖住。
    private var recharge: some View {
        let tint = isLow ? Palette.warning : PaceBar.calm
        return RechargeLink(link: .networkFee, tint: tint, fill: tint.opacity(0.16))
    }

    private var refresh: some View {
        Button(intent: RefreshNetworkIntent()) {
            Image(systemName: "arrow.clockwise").font(.footnote.weight(.semibold)).frame(width: 30, height: 30).background(.fill.tertiary, in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("刷新流量")
    }

    // MARK: 锁屏

    private func short(_ usage: NetworkUsage) -> String {
        usage.isOver ? "超出 \(NetworkUsage.text(usage.extraGB)) GB" : "剩 \(NetworkUsage.text(usage.leftGB)) GB"
    }

    private func line(_ usage: NetworkUsage) -> some View {
        ViewThatFits(in: .horizontal) {
            Label("流量\(short(usage))", systemImage: "wifi")
            Label(short(usage), systemImage: "wifi")
        }
    }

    private func circle(_ usage: NetworkUsage) -> some View {
        Gauge(value: 1 - usage.progress) {
            Image(systemName: "wifi")
        } currentValueLabel: {
            Text("\(Int((usage.isOver ? -usage.extraGB : usage.leftGB).rounded()))").font(.system(.title3, design: .rounded).weight(.semibold)).lockFigure()
        }
        .gaugeStyle(.accessoryCircular)
        .lockRound()
        .accessibilityElement()
        .accessibilityLabel("校园网流量\(short(usage))")
    }

    private func rectangle(_ usage: NetworkUsage) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label("校园网", systemImage: "wifi").font(.caption.weight(.medium)).lockEdge()
            Text(short(usage)).font(.system(.title2, design: .rounded).weight(.semibold)).monospacedDigit().lockFigure().widgetAccentable()
            LockBar(progress: 1 - usage.progress).padding(.bottom, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lockRow()
    }

    private func time(_ usage: NetworkUsage) -> String {
        SchoolCalendar.days(from: usage.readAt, to: now) == 0 ? SchoolCalendar.time(usage.readAt) : SchoolCalendar.monthDay(usage.readAt)
    }

    private func updated(_ usage: NetworkUsage) -> String {
        let day = SchoolCalendar.days(from: usage.readAt, to: now) == 0 ? "" : SchoolCalendar.monthDay(usage.readAt) + " "
        return "\(day)\(SchoolCalendar.time(usage.readAt)) 更新"
    }
}
