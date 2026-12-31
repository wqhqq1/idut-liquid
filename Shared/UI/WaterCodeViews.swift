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
    var bath: BathReading?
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
            if let bath, !isExpired {
                WaterBathLine(bath: bath)
            } else {
                Text(isExpired ? "此码已失效" : "按“确认”后输入，再按“确认”暂停，按“取消”结束")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
            }
        }
        .foregroundStyle(.white)
        .padding(16)
    }
}

/// Apple Watch 智能叠放和 CarPlay 共用小尺寸布局，给空位横条留出一行。
struct WaterCodeCompactCard: View {
    var code: WaterCode
    var bath: BathReading?
    var isExpired = false

    var body: some View {
        let reading = isExpired ? nil : bath
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Image(systemName: "shower.fill").foregroundStyle(Palette.water)
                Text("用水码").fontWeight(.semibold)
                Spacer(minLength: 0)
                Text(isExpired ? "已停用" : code.validityText).foregroundStyle(.secondary)
            }
            .font(.caption2).lineLimit(1).minimumScaleFactor(0.8)
            WaterCodeDigits(code: code, size: reading == nil ? 34 : 28)
                .opacity(isExpired ? 0.4 : 1)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            if let reading { WaterBathLine(bath: reading, compact: true) }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, reading == nil ? 8 : 6)
    }
}

/// 灵动岛展开后的主体。
struct WaterCodeIslandBody: View {
    var code: WaterCode
    var bath: BathReading?
    var isExpired = false

    var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .center) {
                WaterCodeDigits(code: code, size: 42).foregroundStyle(.white).opacity(isExpired ? 0.4 : 1)
                Spacer(minLength: 12)
                DoneButton()
            }
            if let bath, !isExpired { WaterBathLine(bath: bath) }
        }
        .padding(.horizontal, 6)
        .padding(.top, 2)
    }
}

extension BathReading {
    var activityLabel: String {
        let count = availability.map { "共 \($0.total) 位，空余 \($0.free) 位" } ?? summary
        let updated = readAt.map { "，\(SchoolCalendar.time($0)) 更新" } ?? ""
        return "\(name)，\(count)\(updated)"
    }
}

private struct WaterBathLine: View {
    var bath: BathReading
    var compact = false

    var body: some View {
        HStack(spacing: 10) {
            VStack(spacing: compact ? 3 : 5) {
                HStack(alignment: .firstTextBaseline, spacing: compact ? 4 : 8) {
                    Text(bath.name).foregroundStyle(.white.opacity(0.85))
                    Spacer(minLength: 0)
                    Group {
                        if let values = bath.availability {
                            Text(compact ? "余 \(values.free)/\(values.total)" : "空余 \(values.free) / \(values.total)")
                        } else {
                            Text(bath.summary)
                        }
                    }
                    .fontWeight(.semibold).monospacedDigit().foregroundStyle(Palette.water).layoutPriority(2)
                    if let date = bath.readAt {
                        Text(SchoolCalendar.time(date)).monospacedDigit().foregroundStyle(.white.opacity(0.7)).layoutPriority(1)
                    }
                }
                if let values = bath.availability {
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Palette.water.opacity(0.24))
                            if values.free > 0 {
                                Capsule().fill(Palette.water)
                                    .frame(width: proxy.size.width * values.fraction)
                                    .widgetAccentable()
                            }
                        }
                    }
                    .frame(height: compact ? 4 : 6)
                }
            }
            .font(compact ? .caption2 : .caption).lineLimit(1).minimumScaleFactor(0.8)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(bath.activityLabel)
            if !compact {
                Button(intent: RefreshBathIntent()) {
                    Image(systemName: "arrow.clockwise").font(.caption).frame(width: 30, height: 30)
                        .background(.white.opacity(0.16), in: .circle)
                }
                .buttonStyle(.plain).foregroundStyle(.white).accessibilityLabel("刷新浴室空位")
            }
        }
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
            Text("关闭")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(.white.opacity(0.2), in: .capsule)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
    }
}
