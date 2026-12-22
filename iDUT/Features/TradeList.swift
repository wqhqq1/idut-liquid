import SwiftUI

/// 玉兰卡页面里的流水，按天分组。
struct TradeList: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "交易流水") {
                if let log = model.trades.value {
                    Text("本月支出 ¥\(CardTrade.yuan(log.spentThisMonth(now: AppClock.now)))")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            if let error = model.trades.error {
                LoadIssue(error: error) { await model.refreshTrades() }
            }
            if let log = model.trades.value {
                if log.trades.isEmpty {
                    Text("\(SchoolCalendar.monthDay(log.since))以来没有流水")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .card()
                }
                ForEach(log.days) { TradeDay(day: $0) }
                if model.mode == .signedIn { earlier }
            } else if model.trades.isLoading {
                ProgressView("正在读取流水").frame(maxWidth: .infinity).padding(.vertical, 28)
            }
        }
    }

    private var earlier: some View {
        Button { Task { await model.loadEarlierTrades() } } label: {
            Text(model.trades.isLoading ? "正在读取" : "查看更早的流水").frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .disabled(model.trades.isLoading)
    }
}

private struct TradeDay: View {
    var day: TradeLog.Day

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                if day.spent > 0 {
                    Text("支出 \(CardTrade.yuan(day.spent))").font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            .padding(.bottom, 4)
            ForEach(day.trades.indices, id: \.self) { index in
                if index > 0 { Divider().padding(.leading, 48) }
                TradeRow(trade: day.trades[index])
            }
        }
        .card()
    }

    private var title: String {
        let weekday = SchoolCalendar.weekdayName(SchoolCalendar.weekday(of: day.date))
        let date = "\(SchoolCalendar.monthDay(day.date)) \(weekday)"
        switch SchoolCalendar.days(from: day.date, to: AppClock.now) {
        case 0: return "今天 " + weekday
        case 1: return "昨天 " + weekday
        default: return date
        }
    }
}

private struct TradeRow: View {
    var trade: CardTrade

    var body: some View {
        let style = TradeStyle.of(trade)
        HStack(spacing: 12) {
            Image(systemName: style.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(style.tint.solid)
                .frame(width: 36, height: 36)
                .background(style.tint.fill, in: .rect(cornerRadius: 11, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(trade.merchant).font(.body).lineLimit(2)
                Text(SchoolCalendar.time(trade.date)).font(.footnote).monospacedDigit().foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(trade.amountText)
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(trade.isIncome ? AnyShapeStyle(Palette.positive) : AnyShapeStyle(.primary))
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

/// 按商户名猜一个图标。
private struct TradeStyle {
    var symbol: String
    var tint: Palette.Tint

    private static let rules: [(keywords: [String], symbol: String, tint: Int)] = [
        (["浴", "洗澡", "水控", "热水"], "shower.fill", 2),
        (["开水", "饮水", "水房"], "drop.fill", 2),
        (["网费", "网络"], "wifi", 0),
        (["电费", "购电", "电控"], "bolt.fill", 5),
        (["超市", "便利", "商店"], "cart.fill", 4),
        (["打印", "复印", "文印"], "printer.fill", 6),
        (["洗衣"], "washer.fill", 6),
        (["咖啡", "奶茶", "饮品"], "cup.and.saucer.fill", 5),
        (["班车", "校车"], "bus.fill", 6),
        (["医"], "cross.case.fill", 9),
        (["图书"], "book.fill", 2),
        (["食堂", "餐", "饭", "面", "厨", "一层", "二层", "三层", "小吃"], "fork.knife", 1)
    ]

    static func of(_ trade: CardTrade) -> TradeStyle {
        if trade.isIncome { return TradeStyle(symbol: "plus", tint: Palette.tint(3)) }
        let rule = rules.first { rule in rule.keywords.contains { trade.merchant.contains($0) } }
        return TradeStyle(symbol: rule?.symbol ?? "creditcard.fill", tint: Palette.tint(rule?.tint ?? 0))
    }
}
