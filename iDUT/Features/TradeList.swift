import SwiftUI

/// 玉兰卡页面里的流水，按天分组，可以只看一段日期。
struct TradeList: View {
    static let anchor = "trades"

    @Binding var isFiltering: Bool
    @Environment(AppModel.self) private var model

    private var shown: Loadable<TradeLog> { model.tradeRange == nil ? model.trades : model.rangedTrades }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 12) {
            TradeHeader(isFiltering: $isFiltering)
            if let error = shown.error {
                LoadIssue(error: error) {
                    if model.tradeRange == nil { await model.refreshTrades() } else { await model.reloadTradeRange() }
                }
            }
            if let log = shown.value {
                if log.trades.isEmpty {
                    Text(model.tradeRange == nil ? "\(SchoolCalendar.monthDay(log.since))以来没有流水" : "这段时间没有流水")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .card()
                }
                ForEach(log.days) { TradeDay(day: $0) }
                if model.mode == .signedIn && model.tradeRange == nil { earlier }
            } else if shown.isLoading {
                ProgressView("正在读取流水").frame(maxWidth: .infinity).padding(.vertical, 28)
            }
        }
        .id(Self.anchor)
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

/// 标题、合计和筛选按钮。点一下，按钮这块玻璃会展开成选日期的面板。
private struct TradeHeader: View {
    @Binding var isFiltering: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var glass

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            VStack(alignment: .trailing, spacing: 12) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("交易流水").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                        Text(summary).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if !isFiltering {
                        Button("筛选", systemImage: "line.3.horizontal.decrease") { toggle(true) }
                            .buttonStyle(.glass)
                            .tint(model.tradeRange == nil ? Color.primary : Palette.accent)
                            .glassEffectID("filter", in: glass)
                            .accessibilityHint("按日期筛选流水")
                    }
                }
                .frame(minHeight: 46)
                .padding(.horizontal, 4)
                if isFiltering {
                    TradeRangePanel(range: model.tradeRange) { toggle(false) }
                        .glassEffect(.regular, in: .rect(cornerRadius: 24, style: .continuous))
                        .glassEffectID("filter", in: glass)
                }
            }
        }
    }

    private func toggle(_ isOpen: Bool) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) { isFiltering = isOpen }
    }

    private var summary: String {
        let now = AppClock.now
        if let range = model.tradeRange {
            let title = range.title(now: now)
            return model.rangedTrades.value.map { "\(title)支出 ¥\(Money.yuan(TradeLog.spent($0.trades)))" } ?? title
        }
        return model.trades.value.map { "本月支出 ¥\(Money.yuan($0.spentThisMonth(now: now)))" } ?? "最近一个月"
    }
}

/// 选开始和结束日期。
private struct TradeRangePanel: View {
    var close: () -> Void
    private let hasRange: Bool

    @Environment(AppModel.self) private var model
    @State private var start: Date
    @State private var end: Date

    init(range: TradeRange?, close: @escaping () -> Void) {
        let now = AppClock.now
        hasRange = range != nil
        self.close = close
        _start = State(initialValue: range?.start ?? SchoolCalendar.calendar.date(byAdding: .day, value: -6, to: now) ?? now)
        _end = State(initialValue: range?.end ?? now)
    }

    var body: some View {
        VStack(spacing: 14) {
            // 开始选得比结束晚时，另一头跟着走。
            DatePicker("开始日期", selection: $start, in: ...AppClock.now, displayedComponents: .date)
                .onChange(of: start) { if end < start { end = start } }
            DatePicker("结束日期", selection: $end, in: ...AppClock.now, displayedComponents: .date)
                .onChange(of: end) { if start > end { start = end } }
            HStack(spacing: 12) {
                Button {
                    close()
                    if hasRange { Task { await model.showTrades(in: nil) } }
                } label: {
                    Text(hasRange ? "看全部" : "取消").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                Button {
                    close()
                    Task { await model.showTrades(in: TradeRange(from: start, to: end)) }
                } label: {
                    Text("筛选").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Palette.action)
            }
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .font(.body.weight(.semibold))
        }
        .padding(18)
        .environment(\.calendar, SchoolCalendar.calendar)
        .environment(\.timeZone, SchoolCalendar.timeZone)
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
                    Text("支出 \(Money.yuan(day.spent))").font(.footnote).monospacedDigit().foregroundStyle(.secondary)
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
