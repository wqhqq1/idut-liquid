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

/// Apple Watch 智能叠放和 CarPlay 共用小尺寸布局。上下各留一行，中间优先显示用水码。
struct WaterCodeCompactCard: View {
    var code: WaterCode
    var bath: BathReading?
    var isExpired = false

    var body: some View {
        let reading = isExpired ? nil : bath
        GeometryReader { proxy in
            // 小尺寸实时活动在实机上可能只有 72 点高。按实际高度分配字级，
            // 让数字独立居中，避免上下两行的行高把用水码压到最小字号。
            let labelSize = min(11, proxy.size.height * 0.155)
            let digitSize = min(42, proxy.size.height * 0.58)
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    Image(systemName: "shower.fill").foregroundStyle(Palette.water).accessibilityHidden(true)
                    Text(reading?.name ?? "用水码").fontWeight(.semibold).truncationMode(.middle)
                        .accessibilityHidden(reading != nil)
                    Spacer(minLength: 0)
                    Text(isExpired ? "已停用" : code.validityText).foregroundStyle(.secondary).layoutPriority(1)
                }
                Spacer(minLength: 0)
                if let reading {
                    HStack(spacing: 7) {
                        if let values = reading.occupancy {
                            WaterOccupancyBar(fraction: values.fraction).frame(height: 5)
                        }
                        Text(reading.occupancyText)
                            .fontWeight(.semibold).monospacedDigit()
                            .foregroundStyle(Palette.water).layoutPriority(1)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(reading.activityLabel(includeTime: false))
                }
            }
            .font(.system(size: labelSize))
            .lineLimit(1).minimumScaleFactor(0.8)
            .overlay {
                WaterCodeDigits(code: code, size: digitSize, narrowSpacing: true)
                    .opacity(isExpired ? 0.4 : 1)
                    .padding(.top, reading == nil ? labelSize : 0)
                    .accessibilitySortPriority(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, min(4, proxy.size.height * 0.055))
        }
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
    func activityLabel(includeTime: Bool = true) -> String {
        let count = occupancy.map { "共 \($0.total) 位，已占用 \($0.used) 位" } ?? occupancyText
        if includeTime, let readAt { return "\(name)，\(count)，\(SchoolCalendar.time(readAt)) 更新" }
        return "\(name)，\(count)"
    }
}

private struct WaterOccupancyBar: View {
    var fraction: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.water.opacity(0.24))
                if fraction > 0 {
                    Capsule().fill(Palette.water)
                        .frame(width: proxy.size.width * fraction)
                        .widgetAccentable()
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct WaterBathLine: View {
    var bath: BathReading

    var body: some View {
        HStack(spacing: 10) {
            VStack(spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(bath.name).foregroundStyle(.white.opacity(0.85))
                    Spacer(minLength: 0)
                    Text(bath.occupancyText).fontWeight(.semibold).monospacedDigit()
                        .foregroundStyle(Palette.water).layoutPriority(2)
                    if let date = bath.readAt {
                        Text(SchoolCalendar.time(date)).monospacedDigit().foregroundStyle(.white.opacity(0.7)).layoutPriority(1)
                    }
                }
                if let values = bath.occupancy {
                    WaterOccupancyBar(fraction: values.fraction).frame(height: 6)
                }
            }
            .font(.caption).lineLimit(1).minimumScaleFactor(0.8)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(bath.activityLabel())
            Button(intent: RefreshBathIntent()) {
                Image(systemName: "arrow.clockwise").font(.caption).frame(width: 30, height: 30)
                    .background(.white.opacity(0.16), in: .circle)
            }
            .buttonStyle(.plain).foregroundStyle(.white).accessibilityLabel("刷新浴室空位")
        }
    }
}

struct WaterCodeDigits: View {
    var code: WaterCode
    var size: CGFloat
    var narrowSpacing = false

    var body: some View {
        Text(narrowSpacing ? code.spaced.replacingOccurrences(of: " ", with: "\u{2009}") : code.spaced)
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
