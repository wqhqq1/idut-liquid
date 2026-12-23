import AppIntents
import SwiftUI
import WidgetKit

extension Palette {
    /// 灵动岛底色是黑的，用亮一些的蓝。
    static let lesson = Color(red: 0.45, green: 0.72, blue: 1)
    /// 还没上课时用的颜色。
    static let soon = Color(red: 1, green: 0.72, blue: 0.3)
}

/// 上课前倒数到上课，上课后从零往上走。数字由系统自己走，应用关着也准。
/// 应用上课时被叫醒过的话，会改成倒数到下课。
struct ClassCountdown: View {
    var alert: ClassAlert
    var hasBegun: Bool

    var body: some View {
        Group {
            if hasBegun {
                Text(timerInterval: alert.start...alert.end, countsDown: true)
            } else {
                Text(alert.start, style: .timer)
            }
        }
        .monospacedDigit()
        .multilineTextAlignment(.center)
        .lineLimit(1)
    }
}

/// 核心信息都在这个圆环里：上岛后橙色的一圈慢慢走完，走到顶上的蓝点就上课；上课后从蓝点开始填蓝色，走满就下课。
/// 两段叠在一起，都由系统自己走，不用应用更新。
struct ClassRing: View {
    var alert: ClassAlert
    var hasBegun = false
    var showsTime = true
    /// 应用里的样子。系统在应用里不画会自己走的圆环，要自己画。
    var isSample = false

    var body: some View {
        ZStack {
            if isSample {
                Circle().stroke(Palette.soon.opacity(0.25), lineWidth: 7).padding(3.5)
                Circle().trim(from: 0, to: 0.86).stroke(Palette.soon, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90)).padding(3.5)
                Circle().fill(Palette.lesson).frame(width: 7, height: 7).frame(maxHeight: .infinity, alignment: .top)
            } else {
                ZStack {
                    ring(alert.start...max(alert.start, alert.end), countsDown: false, tint: Palette.lesson)
                    if !hasBegun, alert.start.timeIntervalSince(alert.showsAt) > 1 {
                        RingStart(isHole: false).fill(Palette.lesson)
                        // 橙色走完后还剩一个点和淡淡的底，点挖掉，底只在比蓝色亮的地方才看得见。
                        ring(alert.showsAt...alert.start, countsDown: true, tint: Palette.soon)
                            .mask { RingStart(isHole: true).fill(style: FillStyle(eoFill: true)) }
                            .blendMode(.lighten)
                    }
                }
                .compositingGroup()
            }
            if showsTime {
                ClassCountdown(alert: alert, hasBegun: hasBegun)
                    .font(.system(size: 21, weight: .semibold, design: .rounded))
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 13)
            }
        }
    }

    private func ring(_ range: ClosedRange<Date>, countsDown: Bool, tint: Color) -> some View {
        ProgressView(timerInterval: range, countsDown: countsDown, label: { EmptyView() }, currentValueLabel: { EmptyView() })
            .progressViewStyle(.circular)
            .tint(tint)
    }
}

/// 圆环顶上的那个点，或者整块地方只挖掉这个点。
private struct RingStart: Shape {
    var isHole: Bool

    func path(in rect: CGRect) -> Path {
        let size = min(rect.width, rect.height), dot = size * (isHole ? 0.13 : 0.1)
        var path = isHole ? Path(rect) : Path()
        path.addEllipse(in: CGRect(x: rect.midX - dot / 2, y: rect.midY - size * 0.447 - dot / 2, width: dot, height: dot))
        return path
    }
}

extension ClassAlert {
    var hours: String { "\(SchoolCalendar.time(start)) – \(SchoolCalendar.time(end))" }
    var place: String { room ?? "地点未公布" }
}

/// 不想看了就收掉。这节课不会再弹出来，下一节照常。
struct CloseClassButton: View {
    var body: some View {
        Button(intent: EndClassIslandIntent()) {
            Image(systemName: "xmark")
                .font(.footnote.weight(.bold))
                .frame(width: 32, height: 32)
                .background(.white.opacity(0.2), in: .circle)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .accessibilityLabel("关闭")
    }
}

/// 下课以后剩下的一行。
struct ClassOverRow: View {
    var alert: ClassAlert

    var body: some View {
        HStack {
            Text(alert.name).fontWeight(.semibold).lineLimit(1)
            Text("下课了").foregroundStyle(.white.opacity(0.7))
            Spacer(minLength: 12)
            CloseClassButton()
        }
        .font(.subheadline)
        .foregroundStyle(.white)
    }
}

/// 课程名、教室和时间，放在圆环的另一侧。
struct ClassDetails: View {
    var alert: ClassAlert
    var alignment = HorizontalAlignment.leading

    var body: some View {
        VStack(alignment: alignment, spacing: 3) {
            Text(alert.name).font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.8)).lineLimit(1).minimumScaleFactor(0.7)
            Text(alert.place).font(.title3.weight(.bold)).lineLimit(1).minimumScaleFactor(0.6)
            Text(alert.hours).font(.caption).monospacedDigit().foregroundStyle(.white.opacity(0.7))
        }
        .foregroundStyle(.white)
    }
}

/// 锁屏上的样子。
struct ClassBanner: View {
    var alert: ClassAlert
    var hasBegun: Bool
    var isOver: Bool
    var isSample = false

    var body: some View {
        if isOver {
            ClassOverRow(alert: alert).padding(.horizontal, 16).padding(.vertical, 12)
        } else {
            HStack(spacing: 16) {
                ClassRing(alert: alert, hasBegun: hasBegun, isSample: isSample).frame(width: 80, height: 80)
                ClassDetails(alert: alert)
                Spacer(minLength: 0)
                CloseClassButton()
            }
            .foregroundStyle(.white)
            .padding(16)
        }
    }
}

/// Apple Watch 智能叠放用的小尺寸。
struct ClassCompactCard: View {
    var alert: ClassAlert
    var hasBegun: Bool
    var isOver: Bool

    var body: some View {
        HStack(spacing: 10) {
            if isOver {
                Image(systemName: "checkmark.circle.fill").font(.title).foregroundStyle(Palette.lesson)
            } else {
                ClassRing(alert: alert, hasBegun: hasBegun, showsTime: false).frame(width: 38, height: 38)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(alert.name).font(.caption.weight(.semibold)).lineLimit(1)
                Text(isOver ? "下课了" : alert.place).font(.headline).lineLimit(1).minimumScaleFactor(0.6)
                if !isOver { ClassCountdown(alert: alert, hasBegun: hasBegun).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}
