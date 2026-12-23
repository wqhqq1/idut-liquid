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
            case .systemMedium: MediumBalance(balance: balance, spent: spent, fee: fee, updated: updated, waterNotice: waterNotice, showsWater: showsWater, buttons: buttons)
            case .accessoryInline: InlineBalance(amount: balance.amount, spent: spentAmount).privacySensitive()
            case .accessoryCircular: CircularBalance(balance: balance)
            case .accessoryRectangular: RectangularBalance(balance: balance, detail: spentAmount == nil ? updated : spent)
            default: SmallBalance(balance: balance, spent: spent, fee: fee, updated: updated, showsRecharge: showsRecharge)
            }
        } else {
            WidgetNotice(family: family, symbol: "creditcard", title: "还没读到余额")
                .foregroundStyle(family == .systemSmall || family == .systemMedium ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        }
    }

    private var spentAmount: String? { spending?.amount(on: now) }
    private var spent: String { "今日支出 " + (spentAmount ?? "待更新") }

    private var fee: String? { network.map { "网费 ¥\($0.amount)" } }

    private var updated: String {
        guard let readAt else { return "" }
        let day = SchoolCalendar.days(from: readAt, to: now) == 0 ? "" : SchoolCalendar.monthDay(readAt) + " "
        return "\(day)\(SchoolCalendar.time(readAt)) 更新"
    }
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
    var fee: String?
    var updated: String
    var showsRecharge = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .top) {
                Text("玉兰卡").font(.subheadline.weight(.semibold))
                Spacer()
                RefreshButton()
            }
            Spacer(minLength: 0)
            BalanceText(amount: balance.amount, size: 32).widgetAccentable().privacySensitive()
            Text(spent).font(.caption.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).privacySensitive()
            // 放得下就各占一行，小一点的手机上把网费和时间并到一行。
            HStack(alignment: .bottom, spacing: 6) {
                ViewThatFits(in: .vertical) {
                    VStack(alignment: .leading, spacing: 2) {
                        if let fee { small(fee).privacySensitive() }
                        small(updated)
                    }
                    small([fee, updated].compactMap { $0 }.joined(separator: " · "))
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
    var fee: String?
    var updated: String
    var waterNotice: String?
    var showsWater: Bool
    var buttons: [WidgetButton]

    var body: some View {
        HStack(spacing: 16) {
            SmallBalance(balance: balance, spent: spent, fee: fee, updated: updated)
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
        switch button {
        case .nothing: EmptyView()
        case .payCode: Link(destination: AppLink.payCode.url) { tile("付款码", "qrcode", isSquare) }
        case .waterCode:
            WaterCodeButton(isShown: showsWater) { tile(waterNotice ?? (showsWater ? "关闭用水码" : "用水码"), showsWater ? "xmark" : "shower.fill", isSquare) }
        case .recharge: Link(destination: AppLink.recharge.url) { tile("充值", "plus.circle.fill", isSquare) }
        case .networkFee: Link(destination: AppLink.networkFee.url) { tile("充网费", "wifi", isSquare) }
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
        .accessibilityLabel(link == .networkFee ? "网费充值" : "玉兰卡充值")
    }
}

/// 时间上方的一行不能改字号，放不下时换短一点的说法，不让结尾被截掉。
private struct InlineBalance: View {
    var amount: String
    var spent: String?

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

    private func line(_ text: String) -> some View { Label(text, systemImage: "creditcard") }
}

private struct CircularBalance: View {
    var balance: CardBalance

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Image(systemName: "creditcard.fill").font(.caption2).lockEdge()
                Text("¥\(balance.amount.split(separator: ".").first.map(String.init) ?? balance.amount)")
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .lockFigure()
                    .widgetAccentable()
                    .privacySensitive()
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

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Label("玉兰卡", systemImage: "creditcard.fill").font(.caption.weight(.medium)).lockEdge()
            Text("¥\(balance.amount)").font(.system(.title2, design: .rounded).weight(.semibold)).lockFigure().widgetAccentable().privacySensitive()
            Text(detail).font(.caption2).monospacedDigit().foregroundStyle(.secondary).privacySensitive().lockEdge()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lockRow()
    }
}

/// 锁屏余额为什么没显示数字。
enum BalanceCover {
    /// 手机还锁着，系统只让画占位。
    case untilUnlocked
    /// 签名不带“数据保护”权限，系统不会帮忙隐藏，所以点一下才显示。
    case untilTapped

    var hint: String { self == .untilUnlocked ? "解锁后显示" : "点一下显示" }
}

/// 锁屏余额藏起数字时的样子。系统会把占位里的字涂成色块，所以要声明保留原样。
struct CoveredBalance: View {
    var family: WidgetFamily
    var cover: BalanceCover

    private var action: ShowLockBalanceIntent? { cover == .untilTapped ? ShowLockBalanceIntent() : nil }
    private var label: String { "玉兰卡余额，" + cover.hint }

    var body: some View { content.unredacted() }

    @ViewBuilder private var content: some View {
        switch family {
        // 时间上方的一行不能放按钮，点了只会打开应用。
        case .accessoryInline: Label(cover == .untilUnlocked ? "余额解锁后显示" : "余额已隐藏", systemImage: "creditcard")
        case .accessoryRectangular:
            if let action {
                Button(intent: action) { rectangle }.buttonStyle(.plain).accessibilityLabel(label)
            } else {
                rectangle.accessibilityElement(children: .ignore).accessibilityLabel(label)
            }
        default:
            LockCircle(action: action, label: label) {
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
            Text(cover.hint).font(.caption2).foregroundStyle(.secondary).lockEdge()
        }
        .lockRow()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}
