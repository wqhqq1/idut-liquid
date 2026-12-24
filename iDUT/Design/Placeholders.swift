import SwiftUI

/// 占位的字轻轻明暗，表示正在读。
struct Breathing: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.phaseAnimator([1, 0.4]) { view, opacity in view.opacity(opacity) } animation: { _ in .easeInOut(duration: 0.8) }
        }
    }
}

/// 余额的位置。一直按最后那行大字留地方，数字出来前后别处都不动。
struct BalanceSlot: View {
    var amount: String?
    var size: CGFloat
    var unit = MoneyUnit.yuan
    var low: Color?
    /// 没有数字可显示时写的话。为空就是还在读。
    var note: String?

    private static let sample = "00.00"

    var body: some View {
        BalanceText(amount: Self.sample, size: size, unit: unit)
            .hidden()
            .overlay(alignment: Alignment(horizontal: .trailing, vertical: .firstTextBaseline)) {
                Group {
                    if let amount {
                        BalanceText(amount: amount, size: size, unit: unit, low: low)
                    } else if let note {
                        Text(note).foregroundStyle(.secondary)
                    } else {
                        BalanceText(amount: Self.sample, size: size, unit: unit).redacted(reason: .placeholder).modifier(Breathing()).accessibilityLabel("正在读取")
                    }
                }
                .fixedSize()
                .transition(.opacity)
            }
            .animation(.smooth(duration: 0.25), value: amount)
            .accessibilityElement(children: .combine)
    }
}

/// 学校上次给的金额和付款方式。下次一打开就照着排，读到以后不会多一行少一行。
enum RechargeMemory {
    static func amounts(_ kind: RechargeKind) -> [Int]? { UserDefaults.standard.array(forKey: "rechargeAmounts.\(kind)") as? [Int] }

    static func ways(_ kind: RechargeKind) -> [PayWay]? {
        UserDefaults.standard.stringArray(forKey: "rechargeWays.\(kind)").map { $0.compactMap(PayWay.init) }
    }

    /// 图标不分充什么，几个充值页面用的是同一张。
    static func icon(_ way: PayWay) -> String? {
        UserDefaults.standard.dictionary(forKey: "rechargeIcons")?[way.rawValue] as? String
    }

    static func keep(_ desk: RechargeDesk, for kind: RechargeKind) {
        if !desk.icons.isEmpty {
            var icons = UserDefaults.standard.dictionary(forKey: "rechargeIcons") ?? [:]
            for (way, address) in desk.icons { icons[way.rawValue] = address }
            UserDefaults.standard.set(icons, forKey: "rechargeIcons")
        }
        guard !desk.amounts.isEmpty, !desk.ways.isEmpty else { return }
        UserDefaults.standard.set(desk.amounts, forKey: "rechargeAmounts.\(kind)")
        UserDefaults.standard.set(desk.ways.map(\.rawValue), forKey: "rechargeWays.\(kind)")
    }
}
