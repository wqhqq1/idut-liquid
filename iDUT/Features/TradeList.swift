import SwiftUI

/// 玉兰卡页面里的流水，按天分组，可以只看一段日期。
struct TradeList: View {
    static let anchor = "trades"
    /// 展开后的面板，太靠下时页面会稍微往上让一点。
    static let panel = TradeFilter.marker

    @State private var availableWidth: CGFloat = 330
    @Binding var isFiltering: Bool
    @Environment(AppModel.self) private var model

    private var shown: Loadable<TradeLog> { model.tradeRange == nil ? model.trades : model.rangedTrades }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            LazyVStack(alignment: .leading, spacing: 12) {
                TradeHeader()
                list
            }
            .overlay {
                // 和系统菜单一样，点外面就收起。
                if isFiltering { Color.clear.contentShape(.rect).onTapGesture { isFiltering = false }.accessibilityHidden(true) }
            }
            TradeFilter(isOpen: $isFiltering, width: min(330, availableWidth))
        }
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { availableWidth = $0 }
        .id(Self.anchor)
    }

    @ViewBuilder
    private var list: some View {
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

    private var earlier: some View {
        Button { Task { await model.loadEarlierTrades() } } label: {
            Text(model.trades.isLoading ? "正在读取" : "查看更早的流水").frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .disabled(model.trades.isLoading)
    }
}

private struct TradeHeader: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("交易流水").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Text(summary).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
        // 右边留给筛选按钮。
        .padding(.trailing, 96)
        .padding(.leading, 4)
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

/// 筛选按钮。点一下，这块玻璃从按钮原地长成选日期的面板，浮在流水上面，收起时再缩回去。
///
/// 从头到尾是同一块玻璃，只改大小和圆角，里面的两份内容交替模糊，所以看起来是同一个东西在变形。
struct TradeFilter: View {
    static let marker = "filter"

    @Binding var isOpen: Bool
    var width: CGFloat
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var buttonSize = CGSize(width: 88, height: 44)
    @State private var panelSize = CGSize(width: 330, height: 310)

    var body: some View {
        let size = isOpen ? panelSize : buttonSize
        let shape = RoundedRectangle(cornerRadius: isOpen ? 32 : buttonSize.height / 2, style: .continuous)
        ZStack(alignment: .topTrailing) {
            TradeRangePanel(range: model.tradeRange, isOpen: $isOpen)
                .frame(width: width)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGSize.self, of: \.size) { panelSize = $0 }
                .scaleEffect(isOpen || reduceMotion ? 1 : 0.45, anchor: .topTrailing)
                .blur(radius: isOpen || reduceMotion ? 0 : 10)
                .opacity(isOpen ? 1 : 0)
                .allowsHitTesting(isOpen)
                .accessibilityHidden(!isOpen)
                .padding(.bottom, 2)
            Button { isOpen = true } label: {
                Label("筛选", systemImage: "line.3.horizontal.decrease")
                    .font(.body.weight(.medium))
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .foregroundStyle(model.tradeRange == nil ? Color.primary : Palette.accent)
            .fixedSize()
            .onGeometryChange(for: CGSize.self, of: \.size) { buttonSize = $0 }
            .blur(radius: isOpen && !reduceMotion ? 8 : 0)
            .opacity(isOpen ? 0 : 1)
            .allowsHitTesting(!isOpen)
            .accessibilityHidden(isOpen)
            .accessibilityHint("按日期筛选流水")
        }
        .frame(width: size.width, height: size.height, alignment: .topTrailing)
        .clipShape(shape)
        .glassEffect(.regular.interactive(!isOpen), in: shape)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.44, bounce: 0.24), value: isOpen)
        .id(Self.marker)
    }
}

/// 选开始和结束日期。
private struct TradeRangePanel: View {
    var range: TradeRange?
    @Binding var isOpen: Bool

    @Environment(AppModel.self) private var model
    @State private var start = AppClock.now
    @State private var end = AppClock.now

    var body: some View {
        VStack(spacing: 14) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(TradePeriod.allCases, id: \.self) { period in
                    let isChosen = range?.period == period
                    Button { apply(period.range(now: AppClock.now)) } label: {
                        Text(period.title).font(.subheadline.weight(.semibold))
                            .lineLimit(1).minimumScaleFactor(0.75)
                            .frame(maxWidth: .infinity, minHeight: 24)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .tint(isChosen ? Palette.accent : Color.primary)
                    .accessibilityAddTraits(isChosen ? .isSelected : [])
                }
            }
            Divider()
            // 开始选得比结束晚时，另一头跟着走。
            DatePicker("开始日期", selection: $start, in: ...AppClock.now, displayedComponents: .date)
                .onChange(of: start) { if end < start { end = start } }
            DatePicker("结束日期", selection: $end, in: ...AppClock.now, displayedComponents: .date)
                .onChange(of: end) { if start > end { start = end } }
            HStack(spacing: 12) {
                Button {
                    isOpen = false
                    if range != nil { Task { await model.showTrades(in: nil) } }
                } label: {
                    Text(range == nil ? "取消" : "查看全部").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                Button {
                    apply(TradeRange(from: start, to: end))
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
        // 面板一直都在，只是藏在按钮里，所以每次打开时再对一遍日期。
        .onChange(of: isOpen, initial: true) {
            guard isOpen else { return }
            let now = AppClock.now
            start = range?.start ?? SchoolCalendar.calendar.date(byAdding: .day, value: -6, to: now) ?? now
            end = range?.end ?? now
        }
    }

    private func apply(_ range: TradeRange) {
        isOpen = false
        Task { await model.showTrades(in: range) }
    }
}

private struct TradeDay: View {
    var day: TradeLog.Day
    @State private var opened: Opened?

    /// 同一刻可能有两笔一模一样的流水，所以每次点开都算新的。
    private struct Opened: Identifiable {
        let id = UUID()
        var trade: CardTrade
    }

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
                Button { opened = Opened(trade: day.trades[index]) } label: { TradeRow(trade: day.trades[index]) }
                    .buttonStyle(PressScale())
                    .accessibilityHint("查看这笔的详细信息")
            }
        }
        .card()
        .sheet(item: $opened) { TradeDetail(trade: $0.trade) }
        .task {
            // 自动截图用。
            guard UserDefaults.standard.bool(forKey: Preference.startTradeDetail), SchoolCalendar.days(from: day.date, to: AppClock.now) == 1 else { return }
            try? await Task.sleep(for: .seconds(1))
            opened = day.trades.first.map { Opened(trade: $0) }
        }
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
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// 按商户名猜一个图标。
struct TradeStyle {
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
