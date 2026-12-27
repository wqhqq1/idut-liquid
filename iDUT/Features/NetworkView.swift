import SwiftUI

/// 本月校园网流量和网费。
struct NetworkView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        TimelineView(.everyMinute) { context in
            let now = AppClock.adjust(context.date)
            ScrollView {
                VStack(spacing: 16) {
                    if let error = model.usage.error { LoadIssue(error: error) { await model.refreshNetwork() } }
                    if let usage = model.usage.value, usage.isCurrent(at: now) {
                        let use = TrafficUse(model.trafficReadings, now: now)
                        board(usage, now)
                        UsageHistory(days: use.days, fees: use.fees, tint: PaceBar.tint(usage))
                        details(usage, use, now)
                    } else if model.usage.isLoading {
                        ProgressView("正在读取流量").frame(maxWidth: .infinity).padding(.vertical, 60)
                    }
                    if let fee = model.networkBalance { money(fee, now) }
                    Text("套餐每月 20 元，按天扣费，含 150 GB，超出后每 GB 1 元。每日流量按本机两次读数间的时间估算，网费含套餐费和估算的超额费用。可用天数只按套餐费计算。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                }
                .padding(16)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
            .background(Palette.page)
        }
        .task { if model.usage.value?.isDue(at: AppClock.now) != false { await model.refreshNetwork() } }
        .refreshable { await model.pullToRefresh { await $0.refreshNetwork() } }
        .navigationTitle("校园网")
        .softTopEdge()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("打开网页版", systemImage: "safari") { model.openPage("网络自助", SchoolLinks.networkHelp) }
            }
        }
    }

    private func board(_ usage: NetworkUsage, _ now: Date) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                NetworkFigure(usage: usage, size: 52)
                Spacer(minLength: 8)
                Text(usage.paceText).font(.subheadline.weight(.semibold)).foregroundStyle(PaceBar.tint(usage))
            }
            PaceBar(usage: usage, now: now, height: 18)
            HStack {
                Text("已用 \(NetworkUsage.text(usage.usedGB)) GB")
                Spacer()
                Text("共 \(NetworkUsage.text(usage.quotaGB)) GB")
            }
            .font(.subheadline.weight(.medium))
            .monospacedDigit()
            Text("竖线表示本月进度，浅色表示预计月底用量。").font(.footnote).foregroundStyle(.secondary)
        }
        .card(padding: 20)
        .animation(.smooth, value: usage)
    }

    private func details(_ usage: NetworkUsage, _ use: TrafficUse, _ now: Date) -> some View {
        VStack(spacing: 12) {
            if let average = use.perDay {
                row("近两周日均用量", TrafficUse.text(average))
                Divider()
            }
            if usage.isOver {
                row("超出费用约", "¥\(NetworkUsage.text(usage.extraGB * NetworkUsage.extraFeePerGB))")
            } else {
                row("日均可用", "\(NetworkUsage.text(usage.dailyGB(at: now))) GB")
            }
            if let projected = usage.projectedGB {
                Divider()
                row("预计月底用量", "\(NetworkUsage.text(projected)) GB")
            }
            Divider()
            row("更新时间", model.usage.isLoading ? "正在更新" : SchoolCalendar.time(usage.readAt))
        }
        .card()
    }

    private func money(_ fee: String, _ now: Date) -> some View {
        let isLow = model.isLow(.network)
        return VStack(spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("网费余额").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    BalanceText(amount: fee, size: 30, low: isLow ? Palette.warning : nil)
                }
                Spacer()
                SheetButton(sheet: .network) { Text("充值").font(.body.weight(.semibold)).padding(.horizontal, 6) }
                    .buttonStyle(.glassProminent)
                    .tint(Palette.action)
                    .controlSize(.large)
            }
            if let days = NetworkUsage.days(for: fee, from: now), let last = NetworkUsage.lastDay(for: fee, from: now) {
                Divider()
                row("预计可用", "\(days) 天，到 \(SchoolCalendar.monthDay(last))", isLow: isLow)
            }
            Divider()
            row("每日套餐费", String(format: "约 ¥%.2f", NetworkUsage.dailyFee(on: now)))
        }
        .card()
    }

    private func row(_ title: String, _ value: String, isLow: Bool = false) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).font(.body.weight(.semibold)).monospacedDigit().foregroundStyle(isLow ? AnyShapeStyle(Palette.warning) : AnyShapeStyle(.primary))
        }
        .accessibilityElement(children: .combine)
    }
}
