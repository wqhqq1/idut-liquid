import AppIntents
import SwiftUI
import WidgetKit

/// 玉兰卡余额小组件的内容。卡面由外层铺，系统在着色模式下会自动把它拿掉。
///
/// 金额都标成隐私内容：在系统设置里关掉锁屏小组件的锁定访问后，解锁前只显示色块。
struct BalanceWidgetContent: View {
    var balance: CardBalance?
    var readAt: Date?
    var spending: DaySpending?
    var network: NetworkFee?
    var electricity: Electricity?
    var limits: LowLimits?
    var waterNotice: String?
    /// 用水码在灵动岛上，按钮变成关闭。
    var showsWater = false
    /// 中号上的按钮。
    var buttons = WidgetButton.usual
    /// 小号上有没有充值按钮。
    var showsRecharge = true
    var now: Date
    var family: WidgetFamily

    var body: some View {
        if let balance {
            switch family {
            case .systemMedium: MediumBalance(balance: balance, spent: spent, bills: bills, isLow: isLow(.card), updated: updated, waterNotice: waterNotice, showsWater: showsWater, buttons: buttons)
            case .accessoryInline: InlineBalance(amount: balance.amount, spent: spentAmount, isLow: isLow(.card)).privateFigure()
            case .accessoryCircular: CircularBalance(balance: balance, isLow: isLow(.card))
            case .accessoryRectangular: RectangularBalance(balance: balance, detail: spentAmount == nil ? updated : spent, isLow: isLow(.card))
            default: SmallBalance(balance: balance, spent: spent, bills: bills, isLow: isLow(.card), updated: updated, showsRecharge: showsRecharge)
            }
        } else {
            WidgetNotice(family: family, symbol: "creditcard", title: "暂无余额")
                .foregroundStyle(family == .systemSmall || family == .systemMedium ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        }
    }

    private var spentAmount: String? { spending?.amount(on: now) }
    private var spent: String { "今日支出 " + (spentAmount ?? "待更新") }

    /// 卡下面顺带写的网费和电费。
    private var bills: [BillLine] {
        [
            network.map { BillLine(text: "网费 ¥\($0.amount)", isLow: isLow(.network)) },
            electricity.map { BillLine(text: "电费 \(Electricity.text($0.degrees)) 度", isLow: isLow(.electricity)) }
        ].compactMap { $0 }
    }

    private func isLow(_ bill: Bill) -> Bool {
        WidgetSnapshot(balance: balance, network: network, electricity: electricity, limits: limits).isLow(bill, at: now) == true
    }

    private var updated: String {
        guard let readAt else { return "" }
        let day = SchoolCalendar.days(from: readAt, to: now) == 0 ? "" : SchoolCalendar.monthDay(readAt) + " "
        return "\(day)\(SchoolCalendar.time(readAt)) 更新"
    }
}

private struct BillLine: Hashable {
    var text: String
    var isLow: Bool
}

private struct RefreshButton: View {
    var body: some View {
        Button(intent: RefreshBalanceIntent()) {
            Image(systemName: "arrow.clockwise")
                .font(.footnote.weight(.semibold))
                .frame(width: 30, height: 30)
                .background(.white.opacity(0.18), in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("刷新余额")
    }
}

private struct SmallBalance: View {
    var balance: CardBalance
    var spent: String
    var bills: [BillLine]
    var isLow: Bool
    var updated: String
    var showsRecharge = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // 更新时间放到标题下面，底下的地方留给网费和电费。
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("玉兰卡").font(.subheadline.weight(.semibold))
                    small(updated)
                }
                Spacer(minLength: 4)
                RefreshButton()
            }
            Spacer(minLength: 0)
            BalanceText(amount: balance.amount, size: 32, low: isLow ? Palette.warningOnArt : nil).widgetAccentable().privateFigure()
            Text(spent).font(.caption.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).privateFigure()
            HStack(alignment: .bottom, spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(bills, id: \.self) { bill in
                        HStack(spacing: 2) {
                            small(bill.text)
                            if bill.isLow { LowMark(size: 9) }
                        }
                        .foregroundStyle(bill.isLow ? Palette.warningOnArt : .white)
                        .privateFigure()
                    }
                }
                if showsRecharge {
                    Spacer(minLength: 0)
                    RechargeLink(link: .recharge, tint: .white, fill: .black.opacity(0.26))
                }
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func small(_ text: String) -> some View { Text(text).font(.caption2).monospacedDigit().opacity(0.85).lineLimit(1).minimumScaleFactor(0.7) }
}

private struct MediumBalance: View {
    var balance: CardBalance
    var spent: String
    var bills: [BillLine]
    var isLow: Bool
    var updated: String
    var waterNotice: String?
    var showsWater: Bool
    var buttons: [WidgetButton]

    var body: some View {
        HStack(spacing: 16) {
            SmallBalance(balance: balance, spent: spent, bills: bills, isLow: isLow, updated: updated)
            if !buttons.isEmpty { pad.frame(width: buttons.count == 4 ? 156 : 118) }
        }
        .foregroundStyle(.white)
    }

    /// 三个以内竖着排，四个排成两行两列，图标放在字上面。
    @ViewBuilder private var pad: some View {
        if buttons.count == 4 {
            VStack(spacing: 8) {
                ForEach([0, 2], id: \.self) { start in
                    HStack(spacing: 8) { ForEach(buttons[start..<start + 2], id: \.self) { button($0, isSquare: true) } }
                }
            }
        } else {
            VStack(spacing: buttons.count == 3 ? 6 : 8) { ForEach(buttons, id: \.self) { button($0, isSquare: false) } }
        }
    }

    @ViewBuilder private func button(_ button: WidgetButton, isSquare: Bool) -> some View {
        WidgetAction(button: button, showsWater: showsWater, waterNotice: waterNotice) { title, symbol in
            tile(title, symbol, isSquare)
        }
    }

    private func tile(_ title: String, _ symbol: String, _ isSquare: Bool) -> some View {
        let layout = isSquare ? AnyLayout(VStackLayout(spacing: 5)) : AnyLayout(HStackLayout(spacing: 7))
        return layout {
            Image(systemName: symbol).frame(height: isSquare ? 20 : nil)
            Text(title).font(isSquare ? .footnote.weight(.semibold) : .subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, isSquare ? 4 : 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.26), in: .rect(cornerRadius: 14, style: .continuous))
        .contentShape(.rect)
    }
}

/// 小组件上的“充值”小按钮，点了直接打开应用里的充值弹窗。
struct RechargeLink: View {
    var link: AppLink
    var tint: Color
    var fill: Color

    var body: some View {
        Link(destination: link.url) {
            Text("充值")
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
                .padding(.horizontal, 11)
                .frame(height: 28)
                .background(fill, in: .capsule)
                .contentShape(.capsule)
        }
        .fixedSize()
        .accessibilityLabel(link == .networkFee ? "网费充值" : link == .electricityFee ? "电费充值" : "玉兰卡充值")
    }
}

/// 时间上方的一行不能改字号，放不下时换短一点的说法，不让结尾被截掉。
private struct InlineBalance: View {
    var amount: String
    var spent: String?
    var isLow: Bool

    var body: some View {
        if let spent {
            ViewThatFits(in: .horizontal) {
                line("余额 ¥\(amount) · 今日 \(spent)")
                line("¥\(amount) · 今日 \(spent)")
                line("¥\(amount)")
            }
        } else {
            ViewThatFits(in: .horizontal) {
                line("余额 ¥\(amount)")
                line("¥\(amount)")
            }
        }
    }

    private func line(_ text: String) -> some View { Label(text, systemImage: isLow ? "exclamationmark.circle.fill" : "creditcard") }
}

private struct CircularBalance: View {
    var balance: CardBalance
    var isLow: Bool

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Image(systemName: isLow ? "exclamationmark.circle.fill" : "creditcard.fill").font(.caption2).lockEdge()
                Text("¥\(balance.amount.split(separator: ".").first.map(String.init) ?? balance.amount)")
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .lockFigure()
                    .widgetAccentable()
                    .privateFigure()
            }
            .padding(7)
        }
        .lockRound()
        .accessibilityElement()
        .accessibilityLabel("玉兰卡余额 \(balance.amount) 元")
    }
}

private struct RectangularBalance: View {
    var balance: CardBalance
    var detail: String
    var isLow: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Label("玉兰卡", systemImage: isLow ? "exclamationmark.circle.fill" : "creditcard.fill").font(.caption.weight(.medium)).lockEdge()
            Text("¥\(balance.amount)").font(.system(.title2, design: .rounded).weight(.semibold)).lockFigure().widgetAccentable().privateFigure()
            Text(detail).font(.caption2).monospacedDigit().foregroundStyle(.secondary).privateFigure().lockEdge()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lockRow()
    }
}

/// 锁屏上的两种余额共用。
struct LockBalanceEntryView: View {
    var entry: BalanceEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if entry.isCovered {
                CoveredBalance(family: family)
            } else {
                BalanceWidgetContent(balance: entry.balance, readAt: entry.readAt, spending: entry.spending, limits: entry.limits, now: entry.date, family: family)
            }
        }
        .containerBackground(for: .widget) { Color.clear }
        .widgetURL(AppLink.card.url)
    }
}

/// 锁屏余额盖住数字时的样子，点一下显示。系统会把占位里的字涂成色块，所以要声明保留原样。
struct CoveredBalance: View {
    var family: WidgetFamily

    private let label = "玉兰卡余额，轻点显示"

    var body: some View { content.unredacted() }

    @ViewBuilder private var content: some View {
        switch family {
        // 时间上方的一行不能放按钮，点了只会打开应用。
        case .accessoryInline: Label("余额已隐藏", systemImage: "creditcard")
        case .accessoryRectangular: Button(intent: ShowLockBalanceIntent()) { rectangle }.buttonStyle(.plain).accessibilityLabel(label)
        default:
            LockCircle(action: ShowLockBalanceIntent(), label: label) {
                VStack(spacing: 0) {
                    Image(systemName: "creditcard.fill").font(.caption2).lockEdge()
                    Text("¥••").font(.system(.body, design: .rounded).weight(.semibold)).lockFigure().widgetAccentable()
                }
                .lockRound()
            }
        }
    }

    private var rectangle: some View {
        VStack(alignment: .leading, spacing: 1) {
            Label("玉兰卡", systemImage: "creditcard.fill").font(.caption.weight(.medium)).lockEdge()
            Text("¥ ••••").font(.system(.title2, design: .rounded).weight(.semibold)).lockFigure().widgetAccentable()
            Text("轻点显示").font(.caption2).foregroundStyle(.secondary).lockEdge()
        }
        .lockRow()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}

/// 余额小组件和校园看板共用同一组操作，标签由各自的布局提供。
struct WidgetAction<Label: View>: View {
    var button: WidgetButton
    var showsWater: Bool
    var waterNotice: String?
    var tile: (String, String) -> Label

    @ViewBuilder var body: some View {
        switch button {
        case .nothing: EmptyView()
        case .payCode: Link(destination: AppLink.payCode.url) { tile("付款码", "qrcode") }
        case .waterCode:
            WaterCodeButton(isShown: showsWater) { tile(waterNotice ?? (showsWater ? "关闭用水码" : "用水码"), showsWater ? "xmark" : "shower.fill") }
        case .recharge: Link(destination: AppLink.recharge.url) { tile("充值", "plus.circle.fill") }
        case .networkFee: Link(destination: AppLink.networkFee.url) { tile("充网费", "wifi") }
        case .electricity: Link(destination: AppLink.electricityFee.url) { tile("充电费", "bolt.fill") }
        }
    }

}
