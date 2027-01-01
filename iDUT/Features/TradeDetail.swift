import SwiftUI

/// 点开一笔流水看到的详情。
struct TradeDetail: View {
    var trade: CardTrade
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let style = TradeStyle.of(trade)
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    VStack(spacing: 10) {
                        Image(systemName: style.symbol)
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(style.tint.solid)
                            .frame(width: 60, height: 60)
                            .background(style.tint.fill, in: .rect(cornerRadius: 18, style: .continuous))
                            .accessibilityHidden(true)
                        Text(trade.merchant).font(.headline).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(trade.amountText)
                            .font(.system(size: 40, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .foregroundStyle(trade.isIncome ? AnyShapeStyle(Palette.positive) : AnyShapeStyle(.primary))
                            .accessibilityLabel("\(trade.isIncome ? "收入" : "支出") \(Money.yuan(trade.cents)) 元")
                    }
                    VStack(spacing: 0) {
                        row("类型", trade.kind ?? (trade.isIncome ? "收入" : "消费"))
                        row("交易时间", trade.fullTime)
                        if let uploaded = trade.uploadedAt { row("上传时间", CardTrade.fullTime(uploaded)) }
                        if let visits { row("近期消费", visits) }
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity)
                .textSelection(.enabled)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("关闭", systemImage: "xmark") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ title: String, _ value: String) -> some View {
        let label = Text(title).foregroundStyle(.secondary)
        let content = Text(value).monospacedDigit().foregroundStyle(.primary)
        return VStack(alignment: .leading, spacing: 0) {
            // 用完整文字的宽度判断能否并排，窄屏和大字号时让内容独占下一行。
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    label.fixedSize()
                    Spacer(minLength: 16)
                    content.fixedSize()
                }
                VStack(alignment: .leading, spacing: 6) {
                    label
                    content
                }
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 13)
            .accessibilityElement(children: .combine)
            Divider()
        }
    }

    /// 已经读到的流水里，在同一家花了几次、多少钱。
    private var visits: String? {
        guard !trade.isIncome, let log = model.trades.value else { return nil }
        let same = log.trades.filter { $0.merchant == trade.merchant && !$0.isIncome }
        guard same.count > 1 else { return nil }
        return "\(SchoolCalendar.monthDay(log.since))以来 \(same.count) 次，共 ¥\(Money.yuan(TradeLog.spent(same)))"
    }
}
