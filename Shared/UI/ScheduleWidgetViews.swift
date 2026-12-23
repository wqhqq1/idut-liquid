import SwiftUI
import WidgetKit

/// 课表小组件的内容。尺寸由外面传进来，应用里也能拿它做预览。
/// 只列课表，不做倒数和“正在上课”这类状态，那些交给灵动岛。
struct ScheduleWidgetContent: View {
    var table: Timetable?
    var now: Date
    var family: WidgetFamily

    var body: some View {
        if let table {
            let moment = ScheduleMoment(table, at: now)
            switch family {
            case .systemMedium: MediumSchedule(table: table, moment: moment)
            case .systemLarge: LargeSchedule(table: table, moment: moment)
            case .accessoryInline: InlineSchedule(moment: moment)
            case .accessoryCircular: CircularSchedule(moment: moment)
            case .accessoryRectangular: RectangularSchedule(moment: moment)
            default: SmallSchedule(table: table, moment: moment)
            }
        } else {
            WidgetNotice(family: family, symbol: "calendar", title: "还没有课表")
        }
    }
}

extension ScheduleMoment {
    var dayText: String { SchoolCalendar.weekdayName(SchoolCalendar.weekday(of: date)) }
    var weekText: String? { week.map { "第 \($0) 周" } }

    static func range(_ session: ClassSession) -> String {
        "\(SchoolCalendar.time(session.start)) – \(SchoolCalendar.time(session.end))"
    }
}

/// 没有内容可显示时的一句说明。
struct WidgetNotice: View {
    var family: WidgetFamily
    var symbol: String
    var title: String

    /// 共享容器拿不到时，说清楚是签名的原因，免得以为是应用坏了。
    private var detail: String { SharedStore().isAvailable ? "打开 i大工 读取一次" : "当前签名不支持共享数据" }

    var body: some View {
        switch family {
        case .accessoryInline: Label(title, systemImage: symbol)
        case .accessoryCircular: Image(systemName: symbol).font(.title2)
        default:
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: symbol).font(.title2).foregroundStyle(.secondary)
                Text(title).font(.headline)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

private struct SmallSchedule: View {
    var table: Timetable
    var moment: ScheduleMoment

    var body: some View {
        let isToday = !moment.today.isEmpty
        let list = isToday ? moment.today : moment.tomorrow
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 4) {
                Text(isToday || list.isEmpty ? moment.dayText : "明天").foregroundStyle(Palette.accent).widgetAccentable()
                if let week = moment.weekText { Text(week).foregroundStyle(.secondary) }
                Spacer(minLength: 0)
                if list.count > 3 { Text("共 \(list.count) 节").fontWeight(.regular).foregroundStyle(.secondary) }
            }
            .font(.caption.weight(.semibold))
            if list.isEmpty {
                Spacer(minLength: 0)
                NoClassLine(moment: moment)
                Spacer(minLength: 0)
            }
            ForEach(list.prefix(3)) { SmallSessionRow(session: $0, tint: table.tint(for: $0.meeting.name)) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// 小号里的一节课：课名一行，几点在哪一行。
private struct SmallSessionRow: View {
    var session: ClassSession
    var tint: Palette.Tint

    var body: some View {
        HStack(spacing: 7) {
            Capsule().fill(tint.solid).frame(width: 3).widgetAccentable()
            VStack(alignment: .leading, spacing: 0) {
                Text(session.meeting.name).font(.footnote.weight(.semibold)).lineLimit(1)
                Text([SchoolCalendar.time(session.start), session.meeting.room].compactMap { $0 }.joined(separator: " "))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

private struct MediumSchedule: View {
    var table: Timetable
    var moment: ScheduleMoment

    var body: some View {
        let list = moment.today.isEmpty ? moment.tomorrow : moment.today
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                Text(moment.dayText).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.accent).widgetAccentable()
                Text("\(SchoolCalendar.calendar.component(.day, from: moment.date))")
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                Spacer(minLength: 0)
                if let week = moment.weekText { Text(week).font(.caption).foregroundStyle(.secondary) }
                Text(moment.today.isEmpty ? "今天没有课了" : "还有 \(moment.today.count) 节").font(.caption).foregroundStyle(.secondary)
            }
            .frame(width: 78, alignment: .leading)
            VStack(alignment: .leading, spacing: 7) {
                if moment.today.isEmpty && !list.isEmpty {
                    Text("明天").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                ForEach(list.prefix(moment.today.isEmpty ? 2 : 3)) { WidgetSessionRow(session: $0, table: table) }
                if list.isEmpty { NoClassLine(moment: moment) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: list.isEmpty ? .leading : .topLeading)
        }
    }
}

private struct LargeSchedule: View {
    var table: Timetable
    var moment: ScheduleMoment

    var body: some View {
        let room = 7
        let today = moment.today.prefix(5)
        let tomorrow = moment.tomorrow.prefix(max(room - max(today.count, 1), 2))
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                Text("今天 \(SchoolCalendar.monthDay(moment.date))").font(.headline).foregroundStyle(Palette.accent).widgetAccentable()
                Spacer()
                if let week = moment.weekText { Text(week).font(.subheadline).foregroundStyle(.secondary) }
            }
            if today.isEmpty { Text("没有课了").font(.subheadline).foregroundStyle(.secondary) }
            ForEach(today) { WidgetSessionRow(session: $0, table: table) }
            Divider().padding(.vertical, 1)
            Text("明天").font(.headline)
            if tomorrow.isEmpty { NoClassLine(moment: moment) }
            ForEach(tomorrow) { WidgetSessionRow(session: $0, table: table) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct NoClassLine: View {
    var moment: ScheduleMoment

    var body: some View {
        if let next = moment.next, moment.today.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text("下一次上课").font(.caption).foregroundStyle(.secondary)
                Text(next.meeting.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text("\(SchoolCalendar.relativeDay(next.start, now: moment.date)) \(SchoolCalendar.time(next.start))").font(.caption).foregroundStyle(.secondary)
            }
        } else {
            Text(moment.next == nil ? "接下来一周没有课" : "没有课").font(.subheadline).foregroundStyle(.secondary)
        }
    }
}

private struct WidgetSessionRow: View {
    var session: ClassSession
    var table: Timetable

    var body: some View {
        HStack(spacing: 9) {
            Capsule().fill(table.tint(for: session.meeting.name).solid).frame(width: 4).widgetAccentable()
            VStack(alignment: .leading, spacing: 1) {
                Text(session.meeting.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text([ScheduleMoment.range(session), session.meeting.room].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

// MARK: 锁屏

private struct InlineSchedule: View {
    var moment: ScheduleMoment

    var body: some View {
        if let session = moment.today.first ?? moment.next {
            Label("\(prefix(session))\(SchoolCalendar.time(session.start)) \(session.meeting.name)", systemImage: "calendar")
        } else {
            Label("一周内没有课", systemImage: "calendar")
        }
    }

    private func prefix(_ session: ClassSession) -> String {
        let day = SchoolCalendar.relativeDay(session.start, now: moment.date)
        return day == "今天" ? "" : day + " "
    }
}

private struct CircularSchedule: View {
    var moment: ScheduleMoment

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            if let session = moment.today.first(where: { $0.start > moment.date }) ?? moment.today.first {
                VStack(spacing: 0) {
                    Image(systemName: "book.closed.fill").font(.caption).lockEdge()
                    Text(SchoolCalendar.time(session.start))
                        .font(.system(.body, design: .rounded).weight(.semibold).monospacedDigit())
                        .lockFigure()
                    Text("上课").font(.system(size: 9)).lockEdge()
                }
                .padding(.horizontal, 6)
                .widgetAccentable()
            } else {
                VStack(spacing: 1) {
                    Image(systemName: "sun.max.fill").font(.body)
                    Text("没课了").font(.system(size: 10, weight: .medium))
                }
            }
        }
        .lockRound()
    }
}

private struct RectangularSchedule: View {
    var moment: ScheduleMoment

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let session = moment.today.first ?? moment.next {
                Text("\(SchoolCalendar.relativeDay(session.start, now: moment.date)) \(ScheduleMoment.range(session))")
                    .font(.caption.weight(.medium).monospacedDigit()).foregroundStyle(.secondary).lockEdge()
                Text(session.meeting.name).font(.headline).lineLimit(1).minimumScaleFactor(0.7).widgetAccentable()
                Text(session.meeting.room ?? "地点未公布").font(.caption).lockEdge()
            } else {
                Text("课表").font(.caption).foregroundStyle(.secondary)
                Text("接下来一周没有课").font(.headline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lockRow()
    }
}
