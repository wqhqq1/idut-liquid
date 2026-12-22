import AppIntents
import SwiftUI
import WidgetKit

extension Palette {
    /// 灵动岛和 Apple Watch 的底都是黑色，用亮一些的水蓝。
    static let water = Color(red: 0.42, green: 0.80, blue: 1)
}

/// 锁屏上的样子。
struct WaterCodeBanner: View {
    var code: WaterCode
    /// 过了停用时间。应用在后台时没法把它收掉，只能先标明。
    var isExpired = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "shower.fill").foregroundStyle(Palette.water)
                Text("洗浴用水码").font(.subheadline.weight(.semibold))
                Spacer()
                Text(isExpired ? "已停用" : code.validityText).font(.caption).foregroundStyle(.white.opacity(0.75))
            }
            HStack(alignment: .center) {
                WaterCodeDigits(code: code, size: 46).opacity(isExpired ? 0.4 : 1)
                Spacer(minLength: 12)
                DoneButton()
            }
            Text(isExpired ? "这个码不能再用了" : "按“确认”后输入，再按“确认”暂停，按“取消”结束")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.75))
        }
        .foregroundStyle(.white)
        .padding(16)
    }
}

/// Apple Watch 智能叠放和 CarPlay 用的小尺寸。只留码，尽量大。
struct WaterCodeCompactCard: View {
    var code: WaterCode
    var isExpired = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Image(systemName: "shower.fill").foregroundStyle(Palette.water)
                Text("用水码").fontWeight(.semibold)
                Spacer(minLength: 0)
                Text(isExpired ? "已停用" : code.validityText).foregroundStyle(.secondary)
            }
            .font(.caption2)
            WaterCodeDigits(code: code, size: 34)
                .opacity(isExpired ? 0.4 : 1)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

/// 灵动岛展开后的主体。
struct WaterCodeIslandBody: View {
    var code: WaterCode
    var isExpired = false

    var body: some View {
        HStack(alignment: .center) {
            WaterCodeDigits(code: code, size: 42).foregroundStyle(.white).opacity(isExpired ? 0.4 : 1)
            Spacer(minLength: 12)
            DoneButton()
        }
        .padding(.horizontal, 6)
        .padding(.top, 2)
    }
}

struct WaterCodeDigits: View {
    var code: WaterCode
    var size: CGFloat

    var body: some View {
        Text(code.spaced)
            .font(.system(size: size, weight: .bold, design: .rounded).monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .contentTransition(.numericText())
            .accessibilityLabel("用水码 " + code.digits.map(String.init).joined(separator: " "))
    }
}

private struct DoneButton: View {
    var body: some View {
        Button(intent: EndWaterCodeIntent()) {
            Text("用完了")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(.white.opacity(0.2), in: .capsule)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
    }
}
