import SwiftUI

/// 首页记住上一次选的图表，进入月图才补读历史月份。
struct HomeTrends: View {
    var now: Date
    @Environment(AppModel.self) private var model
    @AppStorage(Preference.homeMetric) private var metric: UsageMetric = .spending
    @State private var selection: Date?

    private var series: [DailyUse.Day] {
        switch metric {
        case .spending, .monthlySpending:
            return model.spendingHistory.series(at: now, monthly: metric == .monthlySpending)
        case .traffic, .fee:
            let use = TrafficUse(model.trafficReadings, now: now)
            return metric == .traffic ? use.days : use.fees
        case .power:
            return PowerUse(model.powerReadings, now: now, count: 14).days
        }
    }

    private var tint: Color {
        switch metric {
        case .spending, .monthlySpending: Palette.accent
        case .traffic, .fee: PaceBar.calm
        case .power: Palette.power
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            Picker("用量与支出", selection: $metric) {
                Text("日支出").tag(UsageMetric.spending)
                Text("月支出").tag(UsageMetric.monthlySpending)
                Text("用电").tag(UsageMetric.power)
                Text("流量").tag(UsageMetric.traffic)
                Text("网费").tag(UsageMetric.fee)
            }
            .pickerStyle(.segmented)
            UsageProbe(series: series, metric: metric, tint: tint, selection: $selection, height: 100)
            if metric == .monthlySpending {
                if model.readingMonths {
                    ProgressView("正在补齐月支出").font(.footnote)
                } else if model.monthsError != nil {
                    Button("重新读取月支出") { Task { await model.fillSpendingHistory() } }
                        .buttonStyle(.glass).controlSize(.small)
                }
            }
        }
        .card()
        .onChange(of: metric) { selection = nil }
        .task(id: metric) {
            if metric == .monthlySpending { await model.fillSpendingHistory() }
        }
    }
}
