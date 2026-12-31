import SwiftUI
import WidgetKit

struct ChartData {
    var snapshot: WidgetSnapshot
    var history: SpendingHistory
    var power: [PowerReading]
    var traffic: [TrafficReading]

    static func sample(at now: Date) -> ChartData {
        let snapshot = WidgetSnapshot(balance: SampleData.balance, balanceReadAt: now, spending: DemoData.trades(now: now).spending,
                                      sports: SampleData.sports(now: now), network: SampleData.network(now: now),
                                      usage: SampleData.usage(now: now), electricity: SampleData.electricity(now: now), isDemo: true)
        return ChartData(snapshot: snapshot, history: .demo(at: now), power: SampleData.readings(now: now), traffic: SampleData.traffic(now: now))
    }
}

/// 年支出始终显示 12 个月。按天统计时，宽格放两周，窄格放一周。
struct ChartTile: View {
    var item: DashboardItem
    var data: ChartData
    var now: Date
    var wide: Bool
    var standalone = false

    private var snapshot: WidgetSnapshot { data.snapshot }
    private var count: Int { wide ? 14 : 7 }

    @ViewBuilder var body: some View {
        switch item {
        case .daily:
            chart("今日支出", "creditcard.fill", data.history.days(at: now, count: count), .spending, Palette.accent)
                .privacySensitive()
        case .annual:
            let year = data.history.year(at: now)
            chart("年支出", "creditcard.fill", year.months, .annualSpending, Palette.accent, total: year.totalText)
                .privacySensitive()
        case .power:
            chart("今日用电", "bolt.fill", PowerUse(data.power, now: now, count: count).days, .power, Palette.power)
        case .traffic, .fee:
            let use = TrafficUse(data.traffic, now: now, count: count)
            chart(item == .fee ? "今日网费" : "今日流量", "wifi", item == .fee ? use.fees : use.days, item == .fee ? .fee : .traffic, PaceBar.calm)
        case .cardBalance:
            info("玉兰卡余额", "creditcard.fill", snapshot.balance.map { "¥" + $0.amount },
                 snapshot.spending?.amount(on: now).map { "今日支出 " + $0 }, Palette.accent, bill: .card).privacySensitive()
        case .powerLeft:
            let power = snapshot.electricity
            info("剩余电量", "bolt.fill", power.map { Electricity.text($0.degrees) + " 度" },
                 power.map { PowerText.days($0, PowerUse(data.power, now: now)) }, Palette.power, bill: .electricity)
        case .networkBalance:
            let fee = snapshot.networkBalance
            info("网费余额", "yensign.circle.fill", fee.map { "¥" + $0 },
                 fee.flatMap { NetworkUsage.days(for: $0, from: now) }.map { "约可用 \($0) 天" }, PaceBar.calm, bill: .network).privacySensitive()
        case .networkLeft:
            let usage = snapshot.usage.flatMap { $0.isCurrent(at: now) ? $0 : nil }
            info(usage?.isOver == true ? "超出流量" : "剩余流量", "wifi",
                 usage.map { NetworkUsage.text($0.isOver ? $0.extraGB : $0.leftGB) + " GB" }, usage?.paceText, usage.map(PaceBar.tint) ?? PaceBar.calm)
        case .sports:
            SportsWidgetContent(count: snapshot.sports, now: now, family: wide ? .systemMedium : .systemSmall, inDashboard: true)
        case .none: EmptyView()
        }
    }

    private func heading(_ name: String, _ symbol: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).foregroundStyle(color).widgetAccentable()
            Text(name).fontWeight(.semibold)
        }
        .font(.subheadline).lineLimit(1).minimumScaleFactor(0.75)
    }

    private func figure(_ value: String) -> some View {
        Text(value).font(.system(size: standalone ? 28 : 23, weight: .bold, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.55).monospacedDigit()
    }

    private func chart(_ title: String, _ symbol: String, _ series: [DailyUse.Day], _ metric: UsageMetric, _ tint: Color, total: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                heading(title, symbol, tint)
                Spacer(minLength: 0)
                if wide {
                    Text(metric == .annualSpending ? "过去\(series.count)个月" : "近两周").font(.caption).foregroundStyle(.secondary)
                }
            }
            figure(total ?? metric.text(series.last?.used))
            if series.contains(where: { $0.used != nil }) {
                // 窄格也保留全部月份，从本月往前隔月标注，给两位数的月份留空间。
                let compactMonths = !wide && metric == .annualSpending
                DailyBars(days: series, metric: metric, tint: tint, spacing: wide ? 6 : compactMonths ? 2 : 4,
                          showsDays: true, labelStride: compactMonths ? 2 : 1)
                    .frame(maxHeight: .infinity)
            } else {
                Text(standalone ? "打开玉兰卡同步流水" : "等待更新").font(.caption).foregroundStyle(.secondary)
                    .frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func info(_ title: String, _ symbol: String, _ value: String?, _ note: String?, _ tint: Color, bill: Bill? = nil) -> some View {
        let low = bill.flatMap { snapshot.isLow($0, at: now) } == true
        return VStack(alignment: .leading, spacing: 6) {
            heading(title, symbol, low ? Palette.warning : tint)
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                figure(value ?? "待更新")
                if low { LowMark(size: 14) }
            }
            .foregroundStyle(low ? AnyShapeStyle(Palette.warning) : AnyShapeStyle(.primary))
            if let note { Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7) }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

extension DashboardItem {
    var destination: AppLink {
        switch self {
        case .power, .powerLeft: .electricity
        case .traffic, .fee, .networkLeft, .networkBalance: .network
        case .sports: .sports
        default: .card
        }
    }
}

struct DashboardContent: View {
    var data: ChartData
    var now: Date
    var items: [DashboardItem]
    var buttons: [WidgetButton]

    var body: some View {
        let top = items.prefix(2).filter { $0 != .none }
        let bottom = items.dropFirst(2).filter { $0 != .none }
        VStack(spacing: 12) {
            if !top.isEmpty { row(top) }
            if !top.isEmpty && !bottom.isEmpty { Divider() }
            if !bottom.isEmpty { row(bottom) }
            if top.isEmpty && bottom.isEmpty && buttons.isEmpty {
                Text("长按小组件，选择要显示的图表、信息或按钮。").foregroundStyle(.secondary)
            }
            if !buttons.isEmpty {
                HStack(spacing: 8) {
                    ForEach(buttons, id: \.self) { action in
                        WidgetAction(button: action, showsWater: data.snapshot.showsWater(at: now),
                                     waterNotice: data.snapshot.waterNotice?.text(at: now)) { title, symbol in
                            VStack(spacing: 4) {
                                Image(systemName: symbol).font(.body.weight(.semibold)).widgetAccentable()
                                Text(title).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.65)
                            }
                            .foregroundStyle(Palette.accent)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(Palette.accent.opacity(0.11), in: .rect(cornerRadius: 16, style: .continuous))
                            .contentShape(.rect)
                        }
                    }
                }
            }
        }
    }

    private func row(_ choices: [DashboardItem]) -> some View {
        HStack(spacing: 14) {
            ForEach(choices.indices, id: \.self) { index in
                if index > 0 { Divider() }
                let item = choices[index]
                Link(destination: item.destination.url) {
                    ChartTile(item: item, data: data, now: now, wide: choices.count == 1).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxHeight: .infinity)
    }
}
