import SwiftUI

struct BalanceText: View {
    var amount: String
    var size: CGFloat
    @ScaledMetric(relativeTo: .title) private var scale: CGFloat = 1

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text("¥").font(.system(size: size * 0.6 * scale, weight: .semibold, design: .rounded))
            Text(amount).font(.system(size: size * scale, weight: .bold, design: .rounded)).monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .contentTransition(.numericText())
        .accessibilityElement(children: .combine)
    }
}
