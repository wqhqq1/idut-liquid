import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        @Bindable var bindable = model
        NavigationStack(path: $bindable.homePath) {
            GeometryReader { proxy in
                page(topInset: proxy.safeAreaInsets.top)
            }
            .navigationTitle("首页")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(removing: .title)
            .toolbar {
                if model.mode == .demo {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("登录") { model.isSigningIn = true }.tint(Color.primary)
                    }
                } else {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("刷新", systemImage: "arrow.clockwise") { Task { await model.refreshAll() } }
                            .tint(Color.primary)
                            .disabled(model.timetable.isLoading)
                    }
                }
            }
            .navigationDestination(for: HomePage.self) { page in
                switch page {
                case .exams: ExamsView()
                case .card: CardView()
                }
            }
        }
    }

    private func page(topInset: CGFloat) -> some View {
        TimelineView(.everyMinute) { context in
            let now = AppClock.adjust(context.date)
            ScrollView {
                VStack(spacing: 0) {
                    HomeHeader(now: now, topInset: topInset)
                    content(now: now)
                        .padding(.horizontal, 16)
                        .padding(.top, 20)
                        .padding(.bottom, 24)
                        .frame(maxWidth: 1100)
                }
            }
            .ignoresSafeArea(edges: .top)
            .background(Palette.page)
            .refreshable { await model.pullToRefresh { await $0.refreshAll() } }
        }
    }

    @ViewBuilder
    private func content(now: Date) -> some View {
        if sizeClass == .regular && !typeSize.isAccessibilitySize {
            HStack(alignment: .top, spacing: 20) {
                TodaySection(now: now)
                VStack(spacing: 24) {
                    summary(now: now)
                    PinnedSection()
                }
            }
        } else {
            VStack(spacing: 28) {
                TodaySection(now: now)
                summary(now: now)
                PinnedSection()
            }
        }
    }

    private func summary(now: Date) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return layout {
            BalanceTile(now: now)
            NextExamTile(now: now)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: 顶部

private struct HomeHeader: View {
    var now: Date
    /// 状态栏和导航栏的高度，海面从它们下面开始铺。
    var topInset: CGFloat
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    @ScaledMetric(relativeTo: .largeTitle) private var height: CGFloat = 236

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            SeaScene(phase: DayPhase(now), horizon: 0.75, sunX: sizeClass == .regular ? 0.82 : 0.6)
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(greeting)
                        .font(.largeTitle.weight(.bold))
                        .minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                    Text(dateLine).font(.headline.weight(.medium)).opacity(0.92)
                }
                .foregroundStyle(.white)
                Spacer(minLength: 12)
                actions
            }
            .padding(.horizontal, 20)
            .padding(.top, topInset + 4)
            .padding(.bottom, 20)
            .frame(maxWidth: 1100, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .frame(height: min(height, 380) + topInset)
        .clipped()
    }

    private var greeting: String { "\(DayPhase.greeting(now))，\(model.name)" }

    private var dateLine: String {
        var parts = ["\(SchoolCalendar.monthDay(now)) \(SchoolCalendar.weekdayName(SchoolCalendar.weekday(of: now)))"]
        if let week = model.timetable.value?.week(on: now) { parts.append("第 \(week) 周") }
        if model.mode == .demo { parts.append("演示数据") }
        return parts.joined(separator: " · ")
    }

    private var actions: some View {
        GlassEffectContainer(spacing: 10) {
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    Button("付款码", systemImage: "qrcode") {
                        model.openPage("付款码", SchoolLinks.cardHome, cardPage: .payCode)
                    }
                    Button("成绩", systemImage: "chart.bar.fill") {
                        model.openPage("成绩", SchoolLinks.gradeSheet, agent: .desktop)
                    }
                    Button("校园地图", systemImage: "map.fill") {
                        model.openPage("校园地图", SchoolLinks.campusMap)
                    }
                    Button("网费", systemImage: "wifi") {
                        model.openPage("网络自助", SchoolLinks.networkHelp)
                    }
                }
                // 海面上的蓝字看不清，换成随玻璃明暗变化的黑白字。
                .buttonStyle(.glass)
                .tint(Color.primary)
                .controlSize(.large)
                .padding(.vertical, 6)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
    }
}

// MARK: 今日课程

private struct TodaySection: View {
    var now: Date
    @Environment(AppModel.self) private var model
    @State private var selected: CourseMeeting?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "今日课程") {
                Button("整周课表") { model.tab = .timetable }
            }
            if let error = model.timetable.error {
                LoadIssue(error: error) { await model.refreshTimetable() }
            }
            if let table = model.timetable.value {
                let sessions = table.sessions(on: now)
                if sessions.isEmpty {
                    empty(table)
                } else {
                    VStack(spacing: 0) {
                        ForEach(sessions) { session in
                            Button { selected = session.meeting } label: {
                                SessionRow(session: session, tint: table.tint(for: session.meeting.name), now: now)
                            }
                            .buttonStyle(PressScale())
                            if session.id != sessions.last?.id { Divider().padding(.leading, 78) }
                        }
                    }
                    .card(padding: 6)
                }
            } else if model.timetable.isLoading {
                PlaceholderRows()
            }
        }
        .sheet(item: $selected) { CourseDetail(meeting: $0) }
    }

    private func empty(_ table: Timetable) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "sun.horizon.fill").font(.title2).foregroundStyle(Palette.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text("今天没有课").font(.headline)
                if let next = table.currentOrNext(after: now) {
                    Text("\(SchoolCalendar.relativeDay(next.start, now: now)) \(SchoolCalendar.time(next.start)) \(next.meeting.name)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .card()
    }
}

struct SessionRow: View {
    var session: ClassSession
    var tint: Palette.Tint
    var now: Date

    @Environment(\.dynamicTypeSize) private var typeSize

    private var isPast: Bool { session.end <= now }
    private var isCurrent: Bool { session.start <= now && now < session.end }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .trailing, spacing: 2) {
                Text(SchoolCalendar.time(session.start)).font(.subheadline.weight(.semibold))
                Text(SchoolCalendar.time(session.end)).font(.caption).foregroundStyle(.secondary)
            }
            .monospacedDigit()
            .frame(minWidth: 46, alignment: .trailing)
            Capsule().fill(tint.solid).frame(width: 4)
            VStack(alignment: .leading, spacing: 3) {
                Text(session.meeting.name).font(.body.weight(.semibold)).multilineTextAlignment(.leading)
                Text([session.meeting.room, session.meeting.teachers].compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 4)
            // 特大字号时课程名更要紧，“上课中”由底部的课程条来说。
            if isCurrent && !typeSize.isAccessibilitySize {
                Text("上课中")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint.text)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(tint.fill, in: .capsule)
            } else if isPast {
                Image(systemName: "checkmark").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    .accessibilityLabel("已结束")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 10)
        .padding(.vertical, 12)
        .opacity(isPast ? 0.55 : 1)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

struct PlaceholderRows: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(0..<3, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 4) {
                    Text("课程名称占位").font(.body)
                    Text("教学楼和老师占位文字").font(.subheadline)
                }
            }
        }
        .redacted(reason: .placeholder)
        .card()
        .accessibilityLabel("正在读取")
    }
}

// MARK: 余额与考试

private struct BalanceTile: View {
    var now: Date
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationLink(value: HomePage.card) {
            VStack(alignment: .leading, spacing: 8) {
                Label("玉兰卡", systemImage: "creditcard.fill").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                Spacer(minLength: 4)
                if let balance = model.balance.value {
                    BalanceText(amount: balance.amount, size: 30)
                    Text(updated).font(.caption).foregroundStyle(.secondary)
                } else {
                    Text(model.balance.isLoading ? "读取中" : "没读到").font(.title3.weight(.semibold))
                    if model.balance.error != nil { Text("点开查看原因").font(.caption).foregroundStyle(.secondary) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .card()
        }
        .buttonStyle(PressScale())
    }

    private var updated: String {
        if model.balance.error != nil { return "这次没更新成功" }
        guard let date = model.balance.updatedAt else { return "" }
        return SchoolCalendar.days(from: date, to: now) == 0
            ? "\(SchoolCalendar.time(date)) 更新" : "\(SchoolCalendar.monthDay(date))更新"
    }
}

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

private struct NextExamTile: View {
    var now: Date
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationLink(value: HomePage.exams) {
            VStack(alignment: .leading, spacing: 8) {
                Label("考试", systemImage: "pencil.and.list.clipboard").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                Spacer(minLength: 4)
                if let exam = model.exams.value?.upcoming(at: now).first {
                    Text(countdown(exam)).font(.system(.title, design: .rounded, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
                    Text(exam.courseName).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                } else if model.exams.value != nil {
                    Text("暂无安排").font(.title3.weight(.semibold))
                } else {
                    Text(model.exams.isLoading ? "读取中" : "没读到").font(.title3.weight(.semibold))
                    if model.exams.error != nil { Text("点开查看原因").font(.caption).foregroundStyle(.secondary) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .card()
        }
        .buttonStyle(PressScale())
    }

    private func countdown(_ exam: Exam) -> String {
        guard let days = exam.daysLeft(from: now) else { return exam.start == nil ? "时间待定" : "进行中" }
        switch days {
        case 0: return "今天"
        case 1: return "明天"
        default: return "\(days) 天后"
        }
    }
}

// MARK: 常用服务

private struct PinnedSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "常用服务") {
                Button("全部") { model.tab = .services }
            }
            if !model.pinnedServices.isEmpty {
                ServiceGrid(services: model.pinnedServices).card()
            } else if let error = model.services.error {
                LoadIssue(error: error) { await model.refreshServices() }
            } else {
                Text(model.services.isLoading ? "正在读取学校的服务列表" : "在“服务”里长按一个图标，就能放到这里")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .card()
            }
        }
    }
}
