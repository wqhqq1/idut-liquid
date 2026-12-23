import SwiftUI

struct BalanceText: View {
    var amount: String
    var size: CGFloat
    /// 单位是元时写在前面，是度时写在后面。
    var unit = MoneyUnit.yuan
    /// 余额不足时换的颜色，不缺时为空。
    var low: Color?
    @ScaledMetric(relativeTo: .title) private var scale: CGFloat = 1

    var body: some View {
        // 不缺时不设颜色，跟着外面走：卡面上是白的，白底上是黑的。包成 AnyShapeStyle(.foreground) 会丢掉外面的白色。
        if let low { line.foregroundStyle(low) } else { line }
    }

    private var line: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            if unit == .yuan { small("¥") }
            Text(amount).font(.system(size: size * scale, weight: .bold, design: .rounded)).monospacedDigit()
            if unit == .degree { small("度") }
            if low != nil { LowMark(size: size * 0.5 * scale).padding(.leading, 3) }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .contentTransition(.numericText())
        .accessibilityElement(children: .combine)
    }

    private func small(_ text: String) -> some View { Text(text).font(.system(size: size * 0.6 * scale, weight: .semibold, design: .rounded)) }
}

enum MoneyUnit { case yuan, degree }

/// 余额不足时跟在数字后面的小叹号，不写字。
struct LowMark: View {
    var size: CGFloat

    var body: some View { Image(systemName: "exclamationmark.circle.fill").font(.system(size: size, weight: .semibold)).accessibilityLabel("余额不足") }
}

extension View {
    /// 金额标成隐私内容，用户在系统设置里不许锁屏小组件露出内容时会被遮住。
    func privateFigure() -> some View { modifier(PrivateFigure()) }
}

/// 系统画占位时会把字都涂成色块，但标成隐私的反而会原样露出来，所以那时候不标。
private struct PrivateFigure: ViewModifier {
    @Environment(\.redactionReasons) private var reasons

    @ViewBuilder func body(content: Content) -> some View {
        if reasons.contains(.placeholder) { content } else { content.privacySensitive() }
    }
}
