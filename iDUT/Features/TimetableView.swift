import SwiftUI

struct TimetableView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage(Preference.timetableAsList) private var prefersList = false
    @AppStorage(Preference.showWeekend) private var showWeekend = false
    @State private var week: Int?
    @State private var selected: CourseMeeting?
    @State private var editing: OwnCourse?

    /// 辅助功能的大字号在七列格子里放不下，自动改用列表。
    private var asList: Bool { prefersList || typeSize.isAccessibilitySize }

    var body: some View {
        NavigationStack {
            Group {
                if let table = model.schedule {
                    schedule(table)
                } else if model.timetable.isLoading {
                    ProgressView("正在读取课表").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ContentUnavailableView {
                        Label("课表读取失败", systemImage: "calendar.badge.exclamationmark")
                    } description: {
                        Text(model.timetable.error?.message ?? "请重新读取")
                    } actions: {
                        Button("重新读取") { Task { await model.refreshTimetable() } }.buttonStyle(.glassProminent).tint(Palette.action)
                        Button("打开网页版") { openWebVersion() }.buttonStyle(.glass)
                    }
                }
            }
            .background(Palette.page)
        }
        .sheet(item: $selected) { CourseDetail(meeting: $0) }
        .sheet(item: $editing) { CourseEditor(course: $0) }
        .task {
            if UserDefaults.standard.bool(forKey: Preference.startCourseEditor) { editing = model.ownCourses.first }
        }
    }

    private func schedule(_ table: Timetable) -> some View {
        let now = AppClock.now
        let current = table.week(on: now)
        let shown = week ?? current ?? 1
        let days = showWeekend || table.meetings(inWeek: shown).contains { $0.weekday > 5 } ? 7 : 5
        return Group {
            if asList {
                WeekList(table: table, week: shown, now: now, select: { selected = $0 })
            } else {
                GeometryReader { proxy in
                    // 同一帧内算出日期、课程和时间线的共同列宽，避免横屏的旧宽度撑开竖屏。
                    let columns = DayColumns(timetableWidth: proxy.size.width, days: days, fold: proxy.activeFold)
                    WeekPager(table: table, columns: columns, insets: proxy.safeAreaInsets,
                              week: $week, initial: shown, select: { selected = $0 })
                        .ignoresSafeArea(.container, edges: .horizontal)
                        .safeAreaBar(edge: .top, spacing: 0) {
                            WeekdayHeader(table: table, week: shown, columns: columns, now: now)
                        }
                }
            }
        }
        .safeAreaInset(edge: .bottom, alignment: .trailing, spacing: 0) {
            if let current, current != shown {
                Button("回到本周", systemImage: "arrow.uturn.backward") { go(to: current) }
                    .buttonStyle(.glassProminent).tint(Palette.action)
                    .padding(16)
                    .transition(.scale(scale: 0.95).combined(with: .opacity))
            }
        }
        .animation(.smooth(duration: 0.25), value: shown == current)
        .navigationTitle("第 \(shown) 周")
        .softTopEdge()
        .navigationSubtitle(range(table, shown))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarTitleMenu {
            Picker("选择周次", selection: Binding(get: { shown }, set: { go(to: $0) })) {
                ForEach(1...table.weekCount, id: \.self) { number in
                    Text(number == current ? "第 \(number) 周（本周）" : "第 \(number) 周").tag(number)
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarLeading) {
                Button("添加课程", systemImage: "plus") { editing = newCourse(table) }
                Menu("显示方式", systemImage: "ellipsis") {
                    Toggle("列表显示", systemImage: "list.bullet", isOn: $prefersList)
                    Toggle("始终显示周末", systemImage: "calendar", isOn: $showWeekend)
                    Divider()
                    Button("重新读取", systemImage: "arrow.clockwise") { Task { await model.refreshTimetable() } }
                    Button("打开网页版", systemImage: "safari") { openWebVersion() }
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("上一周", systemImage: "chevron.left") { go(to: shown - 1) }.disabled(shown <= 1)
                Button("下一周", systemImage: "chevron.right") { go(to: shown + 1) }.disabled(shown >= table.weekCount)
            }
        }
        .sensoryFeedback(.selection, trigger: shown)
    }

    private func go(to target: Int) {
        withAnimation(.smooth(duration: 0.3)) { week = target }
    }

    /// 新加的课默认每周都有，从今天这一天开始填。
    private func newCourse(_ table: Timetable) -> OwnCourse {
        OwnCourse(
            weeks: Array(1...table.weekCount),
            times: [.init(weekday: SchoolCalendar.weekday(of: AppClock.now), startUnit: 1, endUnit: min(2, table.slots.count))],
            semesterName: table.semesterName
        )
    }

    private func openWebVersion() {
        model.openPage("课表", SchoolLinks.courseTable, agent: .desktop)
    }

    private func range(_ table: Timetable, _ week: Int) -> String {
        guard let start = table.date(week: week, weekday: 1), let end = table.date(week: week, weekday: 7) else {
            return table.semesterName ?? ""
        }
        return "\(SchoolCalendar.monthDay(start)) – \(SchoolCalendar.monthDay(end))"
    }
}

// MARK: 周视图

private struct WeekPager: View {
    var table: Timetable
    var columns: DayColumns
    var insets: EdgeInsets
    @Binding var week: Int?
    var initial: Int
    var select: (CourseMeeting) -> Void

    @ScaledMetric(relativeTo: .caption) private var unit: CGFloat = 62

    // 转屏后旧的横向偏移仍可能包含上一块屏幕的侧栏宽度。
    // 只重新定位横向分页，当前周保存在父视图，垂直滚动不受影响。
    private struct Viewport: Hashable {
        var width: CGFloat
        var leading: CGFloat
        var trailing: CGFloat
    }

    /// 第一次显示就停在 `initial` 这一周，不用等出现后再滚过去。
    private var position: Binding<Int?> {
        Binding(get: { week ?? initial }, set: { if let value = $0 { week = value } })
    }

    var body: some View {
        let metrics = GridMetrics(slots: table.slots, unit: unit)
        ScrollView(.vertical) {
            // 让翻周动画延伸到两侧。每周的实际列宽仍和安全区里的星期标题一致。
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 0) {
                    ForEach(1...table.weekCount, id: \.self) { number in
                        WeekGrid(table: table, week: number, columns: columns, metrics: metrics, select: select)
                            .padding(.trailing, DayColumns.trailingMargin)
                            .id(number)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
            .scrollPosition(id: position, anchor: .leading)
            .scrollIndicators(.hidden)
            .safeAreaPadding(.leading, insets.leading + GridMetrics.rail)
            .safeAreaPadding(.trailing, insets.trailing)
            .frame(height: metrics.total)
            .railContentArea(insets)
            .id(Viewport(width: columns.width, leading: insets.leading, trailing: insets.trailing))
            .overlay(alignment: .leading) {
                TimeRail(metrics: metrics)
                    .background(Palette.page)
                    .padding(.leading, insets.leading)
            }
            .padding(.vertical, 8)
        }
        .sideRails(insets)
    }
}

private struct TimeRail: View {
    var metrics: GridMetrics

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(metrics.slots, id: \.index) { slot in
                VStack(spacing: 2) {
                    Text("\(slot.index)").font(.footnote.weight(.semibold))
                    Text(slot.startText).font(.caption2).foregroundStyle(.secondary)
                    Text(slot.endText).font(.caption2).foregroundStyle(.secondary)
                }
                .monospacedDigit()
                .minimumScaleFactor(0.7)
                .lineLimit(1)
                .frame(width: GridMetrics.rail, height: metrics.unit)
                .offset(y: metrics.top(slot.index))
            }
        }
        .frame(width: GridMetrics.rail, height: metrics.total, alignment: .topLeading)
        .accessibilityHidden(true)
    }
}

private struct WeekGrid: View {
    var table: Timetable
    var week: Int
    var columns: DayColumns
    var metrics: GridMetrics
    var select: (CourseMeeting) -> Void

    var body: some View {
        let days = columns.days
        ZStack(alignment: .topLeading) {
            ForEach(metrics.slots, id: \.index) { slot in
                Rectangle()
                    .fill(Color(uiColor: .separator).opacity(0.35))
                    .frame(height: 0.5)
                    .offset(y: metrics.top(slot.index))
            }
            // 线画在课程下面，圆点画在上面，这样不会划掉课程里的字。
            NowLine(table: table, week: week, days: days, columns: columns, metrics: metrics)
            ForEach(table.lanes(inWeek: week).filter { $0.meeting.weekday <= days }) { lane in
                let meeting = lane.meeting
                let column = columns.range(meeting.weekday)
                let width = max(1, (column.width - 4) / CGFloat(lane.count))
                Button { select(meeting) } label: {
                    CourseBlock(meeting: meeting, tint: table.tint(for: meeting.name), roomy: width > 88)
                }
                .buttonStyle(PressScale())
                .frame(width: lane.count > 1 ? width - 1 : width, height: metrics.height(from: meeting.startUnit, to: meeting.endUnit) - 4)
                .offset(x: column.minX + 2 + CGFloat(lane.index) * width, y: metrics.top(meeting.startUnit) + 2)
            }
            NowLine(table: table, week: week, days: days, columns: columns, metrics: metrics, onlyDot: true)
        }
        .frame(width: columns.width, height: metrics.total, alignment: .topLeading)
    }
}

private struct CourseBlock: View {
    var meeting: CourseMeeting
    var tint: Palette.Tint
    var roomy: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(meeting.name)
                .font((roomy ? Font.subheadline : .caption).weight(.semibold))
                .lineLimit(roomy ? 3 : 4)
            if let room = meeting.room {
                Text(room).font(roomy ? .caption : .caption2).lineLimit(3).opacity(0.85)
            }
            if roomy, meeting.endUnit > meeting.startUnit, let teachers = meeting.teachers, !teachers.isEmpty {
                Text(teachers).font(.caption).lineLimit(1).opacity(0.8)
            }
            Spacer(minLength: 0)
        }
        .multilineTextAlignment(.leading)
        .minimumScaleFactor(0.8)
        .foregroundStyle(tint.text)
        .padding(roomy ? 9 : 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(tint.fill, in: .rect(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(SchoolCalendar.weekdayName(meeting.weekday))，\(meeting.unitsText)，\(meeting.name)，\(meeting.room ?? "")")
    }
}

/// 今天这一列里的当前时刻。
private struct NowLine: View {
    var table: Timetable
    var week: Int
    var days: Int
    var columns: DayColumns
    var metrics: GridMetrics
    var onlyDot = false

    var body: some View {
        TimelineView(.everyMinute) { context in
            let now = AppClock.adjust(context.date)
            let weekday = SchoolCalendar.weekday(of: now)
            let parts = SchoolCalendar.calendar.dateComponents([.hour, .minute], from: now)
            if table.week(on: now) == week, weekday <= days,
               let y = metrics.offset(minute: (parts.hour ?? 0) * 60 + (parts.minute ?? 0)) {
                let column = columns.range(weekday)
                HStack(spacing: 0) {
                    Circle().frame(width: 7, height: 7)
                    Rectangle().frame(height: 1.5).opacity(onlyDot ? 0 : 1)
                }
                .foregroundStyle(.red)
                .frame(width: max(0, column.width - 4), alignment: .leading)
                .offset(x: column.minX, y: y - 3.5)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }
}

private struct WeekdayHeader: View {
    var table: Timetable
    var week: Int
    var columns: DayColumns
    var now: Date

    var body: some View {
        WeekdayLayout(columns: columns) {
            ForEach(1...columns.days, id: \.self) { weekday in
                let date = table.date(week: week, weekday: weekday)
                let isToday = date.map { SchoolCalendar.days(from: $0, to: now) == 0 } ?? false
                VStack(spacing: 3) {
                    Text(SchoolCalendar.weekdayName(weekday)).font(.caption).foregroundStyle(isToday ? AnyShapeStyle(Palette.accent) : AnyShapeStyle(.secondary))
                    if let date {
                        Text("\(SchoolCalendar.calendar.component(.day, from: date))")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(isToday ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                            .frame(width: 28, height: 28)
                            .background(isToday ? AnyShapeStyle(Color(red: 0.043, green: 0.373, blue: 0.745)) : AnyShapeStyle(.clear), in: .circle)
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.leading, GridMetrics.rail)
        .padding(.trailing, DayColumns.trailingMargin)
        .padding(.bottom, 6)
    }
}

/// 在同一次布局里按新宽度分配日期，避免收起屏幕后旧列宽把整个课表撑开。
private struct WeekdayLayout: Layout {
    var columns: DayColumns

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? columns.width
        let height = subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (index, view) in subviews.enumerated() {
            let column = columns.range(index + 1)
            view.place(at: CGPoint(x: bounds.minX + column.minX, y: bounds.minY), anchor: .topLeading,
                       proposal: ProposedViewSize(width: column.width, height: bounds.height))
        }
    }
}

// MARK: 列表视图

private struct WeekList: View {
    var table: Timetable
    var week: Int
    var now: Date
    var select: (CourseMeeting) -> Void

    var body: some View {
        let meetings = table.meetings(inWeek: week)
        List {
            ForEach(1...7, id: \.self) { weekday in
                let today = meetings.filter { $0.weekday == weekday }
                if !today.isEmpty {
                    Section {
                        ForEach(today) { meeting in
                            Button { select(meeting) } label: { row(meeting) }.foregroundStyle(.primary)
                        }
                    } header: {
                        Text(title(weekday))
                    }
                }
            }
        }
        .overlay {
            if meetings.isEmpty { ContentUnavailableView("这一周没有课", systemImage: "sun.max") }
        }
    }

    private func title(_ weekday: Int) -> String {
        let name = SchoolCalendar.weekdayName(weekday)
        guard let date = table.date(week: week, weekday: weekday) else { return name }
        return "\(name) \(SchoolCalendar.monthDay(date))" + (SchoolCalendar.days(from: date, to: now) == 0 ? "（今天）" : "")
    }

    private func row(_ meeting: CourseMeeting) -> some View {
        HStack(spacing: 12) {
            Capsule().fill(table.tint(for: meeting.name).solid).frame(width: 4)
            VStack(alignment: .leading, spacing: 3) {
                Text(meeting.name).font(.body.weight(.semibold))
                Text("\(table.timeText(for: meeting)) · \(meeting.room ?? "地点未公布")").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}
