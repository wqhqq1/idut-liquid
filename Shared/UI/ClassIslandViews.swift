import SwiftUI
import WidgetKit

extension Palette {
    /// 灵动岛底色是黑的，用亮一些的蓝。
    static let lesson = Color(red: 0.45, green: 0.72, blue: 1)
}

/// 上课前是离上课还有多久，上课后是离下课还有多久。数字由系统自己走，不用应用更新。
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
    }
}

/// 锁屏上的样子。
struct ClassBanner: View {
    var alert: ClassAlert
    var hasBegun: Bool
    var isOver: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(alert.name).font(.headline).lineLimit(1)
                Spacer(minLength: 12)
                Text(isOver ? "已下课" : hasBegun ? "下课还有" : "上课").font(.caption).foregroundStyle(.white.opacity(0.75))
            }
            HStack(alignment: .firstTextBaseline) {
                Text(alert.room ?? "地点未公布").font(.title2.weight(.bold)).minimumScaleFactor(0.6).lineLimit(1)
                Spacer(minLength: 12)
                if !isOver { ClassCountdown(alert: alert, hasBegun: hasBegun).font(.title2.weight(.semibold)).foregroundStyle(Palette.lesson).frame(maxWidth: 110) }
            }
            ProgressView(timerInterval: alert.start...alert.end, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                .tint(Palette.lesson)
            Text("\(SchoolCalendar.time(alert.start)) – \(SchoolCalendar.time(alert.end))").font(.caption).foregroundStyle(.white.opacity(0.75))
        }
        .foregroundStyle(.white)
        .padding(16)
    }
}
