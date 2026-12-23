import AppIntents
import SwiftUI
import WidgetKit

extension Palette {
    /// 灵动岛底色是黑的，用亮一些的蓝。
    static let lesson = Color(red: 0.45, green: 0.72, blue: 1)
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
        .multilineTextAlignment(.trailing)
        .lineLimit(1)
        .foregroundStyle(Palette.lesson)
    }
}

extension ClassAlert {
    var hours: String { "\(SchoolCalendar.time(start)) – \(SchoolCalendar.time(end))" }
    var place: String { room ?? "地点未公布" }

    /// 倒数旁边的小字。
    func caption(hasBegun: Bool) -> String { hasBegun ? "离下课还有" : "\(SchoolCalendar.time(start)) 上课" }
}

enum Trying {
    nonisolated(unsafe) static var way = "0"
    static func draw(_ place: String, _ alert: ClassAlert, _ isStale: Bool) { way = alert.teachers ?? "0"; NSLog("idutprobe 画\(place) 第\(way)种 过期=\(isStale)") }
}

/// 不想看了就收掉。这节课不会再弹出来，下一节照常。
struct CloseClassButton: View {
    var body: some View {
        if Trying.way == "0" { button }
    }

    var button: some View {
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
            Text("已下课").foregroundStyle(.white.opacity(0.7))
            Spacer(minLength: 12)
            CloseClassButton()
        }
        .font(.subheadline)
        .foregroundStyle(.white)
    }
}

/// 锁屏上的样子。
struct ClassBanner: View {
    var alert: ClassAlert
    var hasBegun: Bool
    var isOver: Bool

    var body: some View {
        if isOver {
            ClassOverRow(alert: alert).padding(.horizontal, 16).padding(.vertical, 12)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(alert.name).font(.headline).lineLimit(1)
                    Spacer(minLength: 12)
                    CloseClassButton()
                }
                HStack(alignment: .lastTextBaseline) {
                    Text(alert.place).font(.title.weight(.bold)).minimumScaleFactor(0.5).lineLimit(1)
                    Spacer(minLength: 12)
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(alert.caption(hasBegun: hasBegun)).font(.caption).foregroundStyle(.white.opacity(0.75))
                        ClassCountdown(alert: alert, hasBegun: hasBegun).font(.title2.weight(.semibold)).frame(maxWidth: 120, alignment: .trailing)
                    }
                }
                ClassProgress(alert: alert)
            }
            .foregroundStyle(.white)
            .padding(16)
        }
    }
}

/// 这节课上了多少，自己会走。
struct ClassProgress: View {
    var alert: ClassAlert

    var body: some View {
        if Trying.way < "2" { bar }
    }

    var bar: some View {
        VStack(spacing: 4) {
            ProgressView(timerInterval: alert.start...alert.end, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() }).tint(Palette.lesson)
            HStack {
                Text(SchoolCalendar.time(alert.start))
                Spacer()
                if let teachers = alert.teachers { Text(teachers).lineLimit(1) }
                Spacer()
                Text(SchoolCalendar.time(alert.end))
            }
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.75))
        }
    }
}

/// Apple Watch 智能叠放用的小尺寸。
struct ClassCompactCard: View {
    var alert: ClassAlert
    var hasBegun: Bool
    var isOver: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(alert.name).font(.caption.weight(.semibold)).lineLimit(1)
            Text(alert.place).font(.headline).lineLimit(1).minimumScaleFactor(0.6)
            Spacer(minLength: 0)
            if isOver {
                Text("已下课").font(.caption).foregroundStyle(.secondary)
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text(alert.caption(hasBegun: hasBegun)).font(.caption2).foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    ClassCountdown(alert: alert, hasBegun: hasBegun).font(.body.weight(.semibold))
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}
