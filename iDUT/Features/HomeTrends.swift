import SwiftUI

/// 首页记住上一次选的图表，进入年支出才补读历史月份。
struct HomeTrends: View {
    var now: Date
    @Environment(AppModel.self) private var model
    @AppStorage(Preference.homeMetric) private var metric: UsageMetric = .spending
    @State private var selection: Date?

    private var chart: UsageProbe {
        func probe(_ days: [DailyUse.Day], total: String? = nil) -> UsageProbe {
            UsageProbe(series: days, metric: metric, tint: tint, selection: $selection, height: 100, total: total)
        }
        switch metric {
        case .spending:
            return probe(model.spendingHistory.days(at: now))
        case .annualSpending:
            let year = model.spendingHistory.year(at: now)
            return probe(year.months, total: year.totalText)
        case .traffic, .fee:
            let use = TrafficUse(model.trafficReadings, now: now)
            return probe(metric == .traffic ? use.days : use.fees)
        case .power:
            return probe(PowerUse(model.powerReadings, now: now, count: 14).days)
        }
    }

    private var tint: Color {
        switch metric {
        case .spending, .annualSpending: Palette.accent
        case .traffic, .fee: PaceBar.calm
        case .power: Palette.power
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            Picker("用量与支出", selection: $metric) {
                Text("日支出").tag(UsageMetric.spending)
                Text("年支出").tag(UsageMetric.annualSpending)
                Text("用电").tag(UsageMetric.power)
                Text("流量").tag(UsageMetric.traffic)
                Text("网费").tag(UsageMetric.fee)
            }
            .pickerStyle(.segmented)
            chart
            if metric == .annualSpending {
                if model.readingMonths {
                    ProgressView("正在补齐年支出").font(.footnote)
                } else if model.monthsError != nil {
                    Button("重新读取年支出") { Task { await model.fillSpendingHistory() } }
                        .buttonStyle(.glass).controlSize(.small)
                }
            }
        }
        .card()
        .onChange(of: metric) { selection = nil }
        .task(id: metric) {
            if metric == .annualSpending { await model.fillSpendingHistory() }
        }
    }
}
