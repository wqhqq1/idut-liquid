import AppIntents
import NaturalLanguage
import SwiftUI
import WidgetKit

extension Palette {
    /// 灵动岛底色是黑的，用亮一些的蓝。
    static let lesson = Color(red: 0.45, green: 0.72, blue: 1)
    /// 还没上课时用的颜色。
    static let soon = Color(red: 1, green: 0.72, blue: 0.3)
}

/// 上课前倒数到上课，上课后倒数到下课。数字由系统自己走，应用关着也准。
struct ClassCountdown: View {
    var alert: ClassAlert
    var phase: ClassPhase

    var body: some View {
        Group {
            if phase == .before {
                Text(timerInterval: min(alert.showsAt, alert.start)...alert.start, countsDown: true)
            } else {
                Text(timerInterval: alert.start...alert.end, countsDown: true)
            }
        }
        .monospacedDigit()
        .multilineTextAlignment(.center)
        .lineLimit(1)
    }
}

private extension EnvironmentValues {
    var classIslandHasLimitedWidth: Bool {
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) { return isDynamicIslandLimitedInWidth }
        #endif
        return false
    }
}

/// 灵动岛收起时的课名，排成两行，圆环那侧才不会被撑宽。
struct ClassIslandName: View {
    var name: String
    @Environment(\.classIslandHasLimitedWidth) private var limitedWidth

    var body: some View {
        let lines = IslandName.lines(name, words: words, limitedWidth: limitedWidth).components(separatedBy: "\n")
        let size = IslandName.fontSize(lines, limitedWidth: limitedWidth)
        VStack(alignment: limitedWidth ? .center : .leading, spacing: -1) {
            ForEach(Array(lines.enumerated()), id: \.offset) { line in
                Text(line.element).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .font(.system(size: size, weight: .semibold))
        // 保留两行的高度。Duo 竖向灵动岛按系统给出的宽度收窄，两侧对称留白。
        .fixedSize(horizontal: !limitedWidth, vertical: true)
        .frame(maxWidth: limitedWidth ? IslandName.narrowTextWidth : nil)
        .padding(.horizontal, limitedWidth ? 2 : 0)
        .padding(.leading, !limitedWidth && lines.count > 1 ? 4 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
    }

    /// 每个词从第几个字开始。
    private var words: Set<Int> {
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.setLanguage(.simplifiedChinese)
        tokenizer.string = name
        return Set(tokenizer.tokens(for: name.startIndex..<name.endIndex).map { name.distance(from: name.startIndex, to: $0.lowerBound) })
    }
}

/// 核心信息都在这个圆环里：上岛后橙色的一圈慢慢走完就上课，上课后换成蓝色，走满就下课。由系统自己走，不用应用更新。
struct ClassRing: View {
    var alert: ClassAlert
    var phase = ClassPhase.before
    var showsTime = true
    /// 应用里的样子。系统在应用里不画会自己走的圆环，要自己画。
    var isSample = false

    var body: some View {
        ZStack {
            if isSample {
                Circle().stroke(Palette.soon.opacity(0.25), lineWidth: 7).padding(3.5)
                Circle().trim(from: 0, to: 0.86).stroke(Palette.soon, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90)).padding(3.5)
            } else if phase == .before {
                ring(min(alert.showsAt, alert.start)...alert.start, countsDown: true, tint: Palette.soon)
            } else {
                ring(alert.start...alert.end, countsDown: false, tint: Palette.lesson)
            }
            if showsTime {
                ClassCountdown(alert: alert, phase: phase)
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
    /// 锁屏上有关闭按钮，灵动岛里没有。
    var closes = true

    var body: some View {
        HStack {
            Text(alert.name).fontWeight(.semibold).lineLimit(1)
            Text("下课了").foregroundStyle(.white.opacity(0.7))
            Spacer(minLength: 12)
            if closes { CloseClassButton() }
        }
        .font(.subheadline)
        .foregroundStyle(.white)
    }
}

/// 课程名、教室和时间，放在圆环的另一侧。
struct ClassDetails: View {
    var alert: ClassAlert

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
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
    var phase: ClassPhase
    var isSample = false

    var body: some View {
        if phase == .over {
            ClassOverRow(alert: alert).padding(.horizontal, 16).padding(.vertical, 12)
        } else {
            HStack(spacing: 16) {
                ClassDetails(alert: alert)
                Spacer(minLength: 0)
                CloseClassButton()
                ClassRing(alert: alert, phase: phase, isSample: isSample).frame(width: 80, height: 80)
            }
            .foregroundStyle(.white)
            .padding(16)
        }
    }
}

/// Apple Watch 智能叠放用的小尺寸。
struct ClassCompactCard: View {
    var alert: ClassAlert
    var phase: ClassPhase

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(alert.name).font(.caption.weight(.semibold)).lineLimit(1)
                Text(phase == .over ? "下课了" : alert.place).font(.headline).lineLimit(1).minimumScaleFactor(0.6)
                if phase != .over { ClassCountdown(alert: alert, phase: phase).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            if phase == .over {
                Image(systemName: "checkmark.circle.fill").font(.title).foregroundStyle(Palette.lesson)
            } else {
                ClassRing(alert: alert, phase: phase, showsTime: false).frame(width: 38, height: 38)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}
